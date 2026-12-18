---
name: ops-redis-caching-queue-tuning
description: >-
  Kích hoạt khi: Ứng dụng gặp lỗi OOM command not allowed when used memory > 'maxmemory' trên Redis hoặc mất job trong hàng đợi BullMQ. Cấu hình Redis an toàn và tối ưu hiệu năng cho hai mục đích tách biệt: bộ nhớ đệm (Cache) và hàng đợi tác vụ nền (BullMQ/Queue), thiết lập maxmemory-policy chính xác, persistence (AOF/RDB) và ngăn lỗi mất job hoặc tràn RAM. Đầu ra: Cấu hình redis.conf tách biệt chính sách cho Cache (allkeys-lru) và Queue (noeviction + AOF).
---

# Tối ưu Redis Caching, chính sách Eviction và hàng đợi BullMQ

> **Nhóm chuyên môn:** Hạ tầng Cloud, VPS, DevOps & SecOps | **Repository:** `vbc-official/ops-redis-caching-queue-tuning`

## 1. Khi nào kích hoạt
- Ứng dụng gặp lỗi OOM command not allowed when used memory > 'maxmemory' trên Redis hoặc mất job trong hàng đợi BullMQ.
- Đang dùng chung một instance Redis cho cả Cache lẫn BullMQ/Session khiến chính sách xóa khóa (Eviction) xóa nhầm dữ liệu hàng đợi.
- Cần tăng tốc độ phản hồi API bằng Cache-Aside và đặt TTL chống Cache Stampede.

## 2. Căn cứ pháp lý & Chuẩn nghiệp vụ
- Redis Official Documentation về Memory Optimization, Eviction Policies (allkeys-lru, noeviction) và Persistence (RDB/AOF).
- BullMQ Production Guide: yêu cầu bắt buộc maxmemory-policy=noeviction cho Redis dùng làm Queue.
- Mẫu thiết kế Distributed Caching: Cache-Aside, TTL Jitter chống Thundering Herd.

## 3. Dữ liệu đầu vào cần thu thập
| Thông tin cần có | Mô tả & Yêu cầu cụ thể |
| :--- | :--- |
| **Mục đích sử dụng Redis** | Dùng làm Cache, Session Store, Rate Limiter, hay Job Queue (BullMQ/Sidekiq/Celery). |
| **Dung lượng RAM cấp cho Redis** | Ngân sách RAM tối đa (maxmemory) trên VPS/Cluster. |
| **Yêu cầu độ bền dữ liệu** | Có chấp nhận mất cache khi restart không, hay bắt buộc lưu job queue xuống đĩa (AOF)? |
| **Chính sách bảo mật mạng** | Mật khẩu requirepass/ACL và binding IP nội bộ. |

## 4. Quy trình thực hiện từng bước
### Bước 1: Tách biệt thực thể Redis cho Cache và Queue (BullMQ)
  - Chạy hai instance/container Redis riêng biệt (hoặc hai dịch vụ tách rời): redis-cache dùng cho dữ liệu tạm thời và redis-queue chuyên cho BullMQ/Session.
  - Với redis-cache: đặt maxmemory (ví dụ 512mb) và maxmemory-policy allkeys-lru (hoặc allkeys-lfu), tắt persistence nếu không cần lưu đĩa để giảm I/O.

### Bước 2: Cấu hình chuẩn Production cho Redis chạy BullMQ
  - Bắt buộc đặt maxmemory-policy noeviction trên redis-queue để Redis không bao giờ tự ý xóa dữ liệu hàng đợi khi đầy RAM.
  - Bật appendonly yes với appendfsync everysec (AOF) để đảm bảo các job đang chờ không bị mất khi máy chủ khởi động lại.

### Bước 3: Gia cố bảo mật và tắt lệnh nguy hiểm trên Redis
  - Bind Redis vào 127.0.0.1 hoặc mạng nội bộ Docker/VPN; thiết lập mật khẩu mạnh (requirepass hoặc Redis ACL).
  - Đổi tên hoặc vô hiệu hóa các lệnh nguy hiểm như FLUSHALL, FLUSHDB, CONFIG, KEYS * (thay bằng SCAN trong code).

### Bước 4: Áp dụng chiến lược Cache an toàn trong mã nguồn
  - Luôn đặt thời gian hết hạn (TTL) kèm độ lệch ngẫu nhiên (TTL Jitter, ví dụ 300s + random(0..60s)) để tránh hàng nghìn key hết hạn cùng lúc gây sập DB (Cache Stampede).
  - Với BullMQ: cấu hình removeOnComplete và removeOnFail (giữ tối đa N job gần nhất hoặc theo giờ) để tránh job hoàn thành làm phình đầy RAM Redis.

### Bước 5: Giám sát chỉ số Redis và độ dài hàng đợi
  - Theo dõi used_memory, evicted_keys, keyspace_hits/misses (tính Cache Hit Ratio) qua redis-cli info hoặc Redis Exporter.
  - Thiết lập cảnh báo khi độ dài hàng đợi BullMQ (waiting/failed jobs) tăng bất thường hoặc bộ nhớ vượt 80% maxmemory.

## 5. Công thức & Quy tắc kiểm soát
- Quy tắc Tách Cache và Queue: KHÔNG BAO GIỜ dùng allkeys-lru cho Redis chứa BullMQ; và KHÔNG BAO GIỜ bỏ TTL cho dữ liệu Cache.
- Công thức Cache Hit Ratio = keyspace_hits / (keyspace_hits + keyspace_misses); hệ thống cache hiệu quả thường đạt >= 85%.
- Cấm dùng lệnh KEYS * trên Production vì nó khóa luồng đơn của Redis (O(N)); luôn dùng SCAN.

## 6. Lỗi thường gặp & Checklist nghiệm thu
### Lỗi thực tế cần tránh
- [!] Dùng chung một Redis với chính sách allkeys-lru cho BullMQ, dẫn đến việc khi RAM đầy Redis âm thầm xóa mất trạng thái job và làm treo worker.
- [!] Quên đặt removeOnComplete / removeOnFail trong BullMQ khiến hàng triệu job cũ tích tụ làm tràn bộ nhớ Redis sau vài tuần.
- [!] Mở cổng 6379 công khai ra Internet không mật khẩu khiến kẻ tấn công ghi SSH key hoặc mã độc qua lệnh CONFIG SET.

### Checklist đầu ra bắt buộc
- [ ] Cấu hình redis.conf tách biệt chính sách cho Cache (allkeys-lru) và Queue (noeviction + AOF).
- [ ] Cổng 6379 chỉ lắng nghe nội bộ và có xác thực mật khẩu mạnh.
- [ ] Cấu hình BullMQ có đầy đủ removeOnComplete, removeOnFail và chính sách retry/backoff.
- [ ] Giám sát được used_memory và Cache Hit Ratio trên hệ thống tracking.
