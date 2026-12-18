#!/usr/bin/env python3
"""Python runner and input validator for ops-redis-caching-queue-tuning."""

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List

SKILL_SPEC: Dict[str, Any] = json.loads(r"""{
  "id": "439",
  "slug": "ops-redis-caching-queue-tuning",
  "title": "Tối ưu Redis Caching, chính sách Eviction và hàng đợi BullMQ",
  "description": "Cấu hình Redis an toàn và tối ưu hiệu năng cho hai mục đích tách biệt: bộ nhớ đệm (Cache) và hàng đợi tác vụ nền (BullMQ/Queue), thiết lập maxmemory-policy chính xác, persistence (AOF/RDB) và ngăn lỗi mất job hoặc tràn RAM.",
  "category": "Hạ tầng Cloud, VPS, DevOps & SecOps",
  "language": "vi",
  "nd30Compliant": false,
  "inputsRequired": [
    {
      "field": "Mục đích sử dụng Redis",
      "detail": "Dùng làm Cache, Session Store, Rate Limiter, hay Job Queue (BullMQ/Sidekiq/Celery)."
    },
    {
      "field": "Dung lượng RAM cấp cho Redis",
      "detail": "Ngân sách RAM tối đa (maxmemory) trên VPS/Cluster."
    },
    {
      "field": "Yêu cầu độ bền dữ liệu",
      "detail": "Có chấp nhận mất cache khi restart không, hay bắt buộc lưu job queue xuống đĩa (AOF)?"
    },
    {
      "field": "Chính sách bảo mật mạng",
      "detail": "Mật khẩu requirepass/ACL và binding IP nội bộ."
    }
  ],
  "workflowSteps": [
    {
      "stepTitle": "Tách biệt thực thể Redis cho Cache và Queue (BullMQ)",
      "actions": [
        "Chạy hai instance/container Redis riêng biệt (hoặc hai dịch vụ tách rời): redis-cache dùng cho dữ liệu tạm thời và redis-queue chuyên cho BullMQ/Session.",
        "Với redis-cache: đặt maxmemory (ví dụ 512mb) và maxmemory-policy allkeys-lru (hoặc allkeys-lfu), tắt persistence nếu không cần lưu đĩa để giảm I/O."
      ]
    },
    {
      "stepTitle": "Cấu hình chuẩn Production cho Redis chạy BullMQ",
      "actions": [
        "Bắt buộc đặt maxmemory-policy noeviction trên redis-queue để Redis không bao giờ tự ý xóa dữ liệu hàng đợi khi đầy RAM.",
        "Bật appendonly yes với appendfsync everysec (AOF) để đảm bảo các job đang chờ không bị mất khi máy chủ khởi động lại."
      ]
    },
    {
      "stepTitle": "Gia cố bảo mật và tắt lệnh nguy hiểm trên Redis",
      "actions": [
        "Bind Redis vào 127.0.0.1 hoặc mạng nội bộ Docker/VPN; thiết lập mật khẩu mạnh (requirepass hoặc Redis ACL).",
        "Đổi tên hoặc vô hiệu hóa các lệnh nguy hiểm như FLUSHALL, FLUSHDB, CONFIG, KEYS * (thay bằng SCAN trong code)."
      ]
    },
    {
      "stepTitle": "Áp dụng chiến lược Cache an toàn trong mã nguồn",
      "actions": [
        "Luôn đặt thời gian hết hạn (TTL) kèm độ lệch ngẫu nhiên (TTL Jitter, ví dụ 300s + random(0..60s)) để tránh hàng nghìn key hết hạn cùng lúc gây sập DB (Cache Stampede).",
        "Với BullMQ: cấu hình removeOnComplete và removeOnFail (giữ tối đa N job gần nhất hoặc theo giờ) để tránh job hoàn thành làm phình đầy RAM Redis."
      ]
    },
    {
      "stepTitle": "Giám sát chỉ số Redis và độ dài hàng đợi",
      "actions": [
        "Theo dõi used_memory, evicted_keys, keyspace_hits/misses (tính Cache Hit Ratio) qua redis-cli info hoặc Redis Exporter.",
        "Thiết lập cảnh báo khi độ dài hàng đợi BullMQ (waiting/failed jobs) tăng bất thường hoặc bộ nhớ vượt 80% maxmemory."
      ]
    }
  ],
  "rules": [
    "Quy tắc Tách Cache và Queue: KHÔNG BAO GIỜ dùng allkeys-lru cho Redis chứa BullMQ; và KHÔNG BAO GIỜ bỏ TTL cho dữ liệu Cache.",
    "Công thức Cache Hit Ratio = keyspace_hits / (keyspace_hits + keyspace_misses); hệ thống cache hiệu quả thường đạt >= 85%.",
    "Cấm dùng lệnh KEYS * trên Production vì nó khóa luồng đơn của Redis (O(N)); luôn dùng SCAN."
  ],
  "pitfalls": [
    "Dùng chung một Redis với chính sách allkeys-lru cho BullMQ, dẫn đến việc khi RAM đầy Redis âm thầm xóa mất trạng thái job và làm treo worker.",
    "Quên đặt removeOnComplete / removeOnFail trong BullMQ khiến hàng triệu job cũ tích tụ làm tràn bộ nhớ Redis sau vài tuần.",
    "Mở cổng 6379 công khai ra Internet không mật khẩu khiến kẻ tấn công ghi SSH key hoặc mã độc qua lệnh CONFIG SET."
  ],
  "checklist": [
    "Cấu hình redis.conf tách biệt chính sách cho Cache (allkeys-lru) và Queue (noeviction + AOF).",
    "Cổng 6379 chỉ lắng nghe nội bộ và có xác thực mật khẩu mạnh.",
    "Cấu hình BullMQ có đầy đủ removeOnComplete, removeOnFail và chính sách retry/backoff.",
    "Giám sát được used_memory và Cache Hit Ratio trên hệ thống tracking."
  ]
}""")


def build_template() -> Dict[str, str]:
    """Create starter JSON keyed by every required field."""
    return {item["field"]: "" for item in SKILL_SPEC["inputsRequired"]}


def validate_payload(payload: Dict[str, Any]) -> Dict[str, Any]:
    """Validate input JSON against required fields."""
    missing: List[str] = []
    present: List[str] = []
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        val = payload.get(field)
        if val is None or (isinstance(val, str) and not val.strip()):
            missing.append(field)
        else:
            present.append(field)
    total = len(SKILL_SPEC["inputsRequired"])
    score = round((len(present) / total) * 100, 1) if total else 100.0
    return {
        "skill": SKILL_SPEC["slug"],
        "ready": len(missing) == 0,
        "readinessPercent": score,
        "presentFields": present,
        "missingFields": missing,
    }


def render_runbook(payload: Dict[str, Any]) -> str:
    """Render structured Markdown runbook from supplied inputs."""
    lines = [
        f"# Runbook: [{SKILL_SPEC['id']}] {SKILL_SPEC['title']}",
        f"- Category: {SKILL_SPEC['category']}",
        "",
        "## Provided Inputs",
    ]
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        lines.append(f"- **{field}**: {payload.get(field, '<missing>')}")
    lines.append("")
    lines.append("## Workflow Steps")
    for idx, step in enumerate(SKILL_SPEC["workflowSteps"], start=1):
        lines.append(f"{idx}. **{step['stepTitle']}**")
        for act in step["actions"]:
            lines.append(f"   - {act}")
    lines.append("")
    lines.append("## Checklist")
    for chk in SKILL_SPEC["checklist"]:
        lines.append(f"- [ ] {chk}")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=f"Runner for {SKILL_SPEC['slug']}")
    parser.add_argument("--info", action="store_true")
    parser.add_argument("--checklist", action="store_true")
    parser.add_argument("--template", metavar="FILE")
    parser.add_argument("--validate", metavar="FILE")
    parser.add_argument("--runbook", metavar="FILE")
    args = parser.parse_args()

    if args.template:
        out_path = Path(args.template)
        out_path.write_text(json.dumps(build_template(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Wrote starter input template to {out_path}")
        return 0
    if args.validate:
        data = json.loads(Path(args.validate).read_text(encoding="utf-8"))
        report = validate_payload(data)
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0 if report["ready"] else 2
    if args.runbook:
        data = json.loads(Path(args.runbook).read_text(encoding="utf-8"))
        print(render_runbook(data))
        return 0
    if args.checklist:
        for idx, chk in enumerate(SKILL_SPEC["checklist"], start=1):
            print(f"{idx}. [ ] {chk}")
        return 0

    print(json.dumps({
        "id": SKILL_SPEC["id"],
        "slug": SKILL_SPEC["slug"],
        "title": SKILL_SPEC["title"],
        "category": SKILL_SPEC["category"],
        "requiredInputCount": len(SKILL_SPEC["inputsRequired"]),
        "workflowStepCount": len(SKILL_SPEC["workflowSteps"]),
    }, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
