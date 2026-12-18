import fs from "node:fs";
import path from "node:path";

export interface SkillInputSpec {
  field: string;
  detail: string;
}

export interface WorkflowStepSpec {
  stepTitle: string;
  actions: string[];
}

export interface SkillSpecification {
  id: string;
  slug: string;
  title: string;
  description: string;
  category: string;
  language: string;
  inputsRequired: SkillInputSpec[];
  workflowSteps: WorkflowStepSpec[];
  rules: string[];
  pitfalls: string[];
  checklist: string[];
}

export interface ValidationSummary {
  slug: string;
  ready: boolean;
  readinessPercent: number;
  presentFields: string[];
  missingFields: string[];
}

export const SKILL_SPEC: SkillSpecification = {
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
};

export function createInputTemplate(): Record<string, string> {
  const template: Record<string, string> = {};
  for (const item of SKILL_SPEC.inputsRequired) {
    template[item.field] = "";
  }
  return template;
}

export function validateSkillInput(payload: Record<string, unknown>): ValidationSummary {
  const presentFields: string[] = [];
  const missingFields: string[] = [];
  for (const item of SKILL_SPEC.inputsRequired) {
    const raw = payload[item.field];
    const hasValue = raw !== undefined && raw !== null && String(raw).trim().length > 0;
    if (hasValue) presentFields.push(item.field);
    else missingFields.push(item.field);
  }
  const total = SKILL_SPEC.inputsRequired.length;
  const readinessPercent = total > 0 ? Math.round((presentFields.length / total) * 1000) / 10 : 100;
  return { slug: SKILL_SPEC.slug, ready: missingFields.length === 0, readinessPercent, presentFields, missingFields };
}

function runCli(): void {
  const args = process.argv.slice(2);
  if (args.includes("--checklist")) {
    console.log(SKILL_SPEC.checklist.map((item, idx) => `${idx + 1}. [ ] ${item}`).join("\n"));
    return;
  }
  const tplIdx = args.indexOf("--template");
  if (tplIdx !== -1 && args[tplIdx + 1]) {
    const outPath = path.resolve(args[tplIdx + 1]);
    fs.writeFileSync(outPath, JSON.stringify(createInputTemplate(), null, 2) + "\n", "utf8");
    console.log("Wrote template:", outPath);
    return;
  }
  const valIdx = args.indexOf("--validate");
  if (valIdx !== -1 && args[valIdx + 1]) {
    const parsed = JSON.parse(fs.readFileSync(path.resolve(args[valIdx + 1]), "utf8")) as Record<string, unknown>;
    const result = validateSkillInput(parsed);
    console.log(JSON.stringify(result, null, 2));
    if (!result.ready) process.exitCode = 2;
    return;
  }
  console.log(JSON.stringify({
    id: SKILL_SPEC.id,
    slug: SKILL_SPEC.slug,
    title: SKILL_SPEC.title,
    category: SKILL_SPEC.category,
    inputs: SKILL_SPEC.inputsRequired.map((x) => x.field),
  }, null, 2));
}

if (process.argv[1] && process.argv[1].endsWith("skill_runner.ts")) {
  runCli();
}
