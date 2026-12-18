#!/usr/bin/env bash
set -euo pipefail

SKILL_ID="439"
SKILL_SLUG="ops-redis-caching-queue-tuning"
REPO_URL="https://github.com/vbc-official/ops-redis-caching-queue-tuning.git"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

show_help() {
  cat <<EOF
Usage: bash scripts/quickstart.sh [--info | --inputs | --checklist | --template FILE | --validate FILE | --install DIR]
Skill: [${SKILL_ID}] ${SKILL_SLUG}
EOF
}

show_info() {
  printf 'Skill ID: %s\n' "${SKILL_ID}"
  printf 'Slug:     %s\n' "${SKILL_SLUG}"
  printf 'Repo:     %s\n' "${REPO_URL}"
}

show_inputs() {
  printf 'Required inputs for %s:\n' "${SKILL_SLUG}"
  printf '  - %s: %s\n' "Mục đích sử dụng Redis" "Dùng làm Cache, Session Store, Rate Limiter, hay Job Queue (BullMQ/Sidekiq/Celery)."
  printf '  - %s: %s\n' "Dung lượng RAM cấp cho Redis" "Ngân sách RAM tối đa (maxmemory) trên VPS/Cluster."
  printf '  - %s: %s\n' "Yêu cầu độ bền dữ liệu" "Có chấp nhận mất cache khi restart không, hay bắt buộc lưu job queue xuống đĩa (AOF)?"
  printf '  - %s: %s\n' "Chính sách bảo mật mạng" "Mật khẩu requirepass/ACL và binding IP nội bộ."
}

show_checklist() {
  printf 'Verification checklist for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. [ ] Cấu hình redis.conf tách biệt chính sách cho Cache (allkeys-lru) và Queue (noeviction + AOF)."
  printf '%s\n' "2. [ ] Cổng 6379 chỉ lắng nghe nội bộ và có xác thực mật khẩu mạnh."
  printf '%s\n' "3. [ ] Cấu hình BullMQ có đầy đủ removeOnComplete, removeOnFail và chính sách retry/backoff."
  printf '%s\n' "4. [ ] Giám sát được used_memory và Cache Hit Ratio trên hệ thống tracking."
}

MODE="${1:---info}"
case "${MODE}" in
  --help|-h) show_help ;;
  --info) show_info ;;
  --inputs) show_inputs ;;
  --checklist) show_checklist ;;
  --playbook)
    printf 'Workflow Playbook for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. Tách biệt thực thể Redis cho Cache và Queue (BullMQ)"
  printf '   - %s\n' "Chạy hai instance/container Redis riêng biệt (hoặc hai dịch vụ tách rời): redis-cache dùng cho dữ liệu tạm thời và redis-queue chuyên cho BullMQ/Session."
  printf '   - %s\n' "Với redis-cache: đặt maxmemory (ví dụ 512mb) và maxmemory-policy allkeys-lru (hoặc allkeys-lfu), tắt persistence nếu không cần lưu đĩa để giảm I/O."
  printf '%s\n' "2. Cấu hình chuẩn Production cho Redis chạy BullMQ"
  printf '   - %s\n' "Bắt buộc đặt maxmemory-policy noeviction trên redis-queue để Redis không bao giờ tự ý xóa dữ liệu hàng đợi khi đầy RAM."
  printf '   - %s\n' "Bật appendonly yes với appendfsync everysec (AOF) để đảm bảo các job đang chờ không bị mất khi máy chủ khởi động lại."
  printf '%s\n' "3. Gia cố bảo mật và tắt lệnh nguy hiểm trên Redis"
  printf '   - %s\n' "Bind Redis vào 127.0.0.1 hoặc mạng nội bộ Docker/VPN; thiết lập mật khẩu mạnh (requirepass hoặc Redis ACL)."
  printf '   - %s\n' "Đổi tên hoặc vô hiệu hóa các lệnh nguy hiểm như FLUSHALL, FLUSHDB, CONFIG, KEYS * (thay bằng SCAN trong code)."
  printf '%s\n' "4. Áp dụng chiến lược Cache an toàn trong mã nguồn"
  printf '   - %s\n' "Luôn đặt thời gian hết hạn (TTL) kèm độ lệch ngẫu nhiên (TTL Jitter, ví dụ 300s + random(0..60s)) để tránh hàng nghìn key hết hạn cùng lúc gây sập DB (Cache Stampede)."
  printf '   - %s\n' "Với BullMQ: cấu hình removeOnComplete và removeOnFail (giữ tối đa N job gần nhất hoặc theo giờ) để tránh job hoàn thành làm phình đầy RAM Redis."
  printf '%s\n' "5. Giám sát chỉ số Redis và độ dài hàng đợi"
  printf '   - %s\n' "Theo dõi used_memory, evicted_keys, keyspace_hits/misses (tính Cache Hit Ratio) qua redis-cli info hoặc Redis Exporter."
  printf '   - %s\n' "Thiết lập cảnh báo khi độ dài hàng đợi BullMQ (waiting/failed jobs) tăng bất thường hoặc bộ nhớ vượt 80% maxmemory."
    printf '\nRules & Guardrails:\n'
  printf '  * %s\n' "Quy tắc Tách Cache và Queue: KHÔNG BAO GIỜ dùng allkeys-lru cho Redis chứa BullMQ; và KHÔNG BAO GIỜ bỏ TTL cho dữ liệu Cache."
  printf '  * %s\n' "Công thức Cache Hit Ratio = keyspace_hits / (keyspace_hits + keyspace_misses); hệ thống cache hiệu quả thường đạt >= 85%."
  printf '  * %s\n' "Cấm dùng lệnh KEYS * trên Production vì nó khóa luồng đơn của Redis (O(N)); luôn dùng SCAN."
    ;;
  --template)
    OUT_FILE="${2:-input-template.json}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --template "${OUT_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --template "${OUT_FILE}"; fi
    ;;
  --validate)
    IN_FILE="${2:?Missing input JSON file path}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --validate "${IN_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --validate "${IN_FILE}"; fi
    ;;
  --install)
    TARGET_DIR="${2:-.agents/skills/${SKILL_SLUG}}"
    git clone "${REPO_URL}" "${TARGET_DIR}"
    ;;
  *)
    show_help
    exit 1
    ;;
esac
