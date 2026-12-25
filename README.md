# Rikkei DevOps — Module 05 / Session 08 / Exercise 01

## Mục tiêu

Triển khai GitHub Actions self-hosted runner trong container, tái hiện lỗi Docker CLI không kết nối được daemon, xác định nguyên nhân từ runtime evidence, sau đó cấp kết nối DooD qua Unix socket của một Ubuntu VM riêng và xác minh bằng workflow GitHub Actions thực tế.

`demo-app/Dockerfile` chỉ là **test fixture** tối giản để kiểm tra `docker build`/`docker run`; đây không phải ứng dụng nghiệp vụ QuickBite.

## Kiến trúc và sự cố

Docker CLI chỉ gửi API request; `dockerd` là daemon xử lý build và container. Trên Linux, CLI mặc định dùng Unix socket `/var/run/docker.sock`. Container không tự nhìn thấy socket của host, vì filesystem namespace được cô lập.

| Giai đoạn | Cấu hình | Kết quả |
|---|---|---|
| A — legacy | Runner container có Docker CLI, không mount socket; không daemon lồng nhau/endpoint TCP | Workflow được giao cho runner và `docker info` thất bại; xem [run lỗi #51777357161](https://github.com/ng-trng-phcc/md05_ss08_bai_01/actions/runs/51777357161) |
| B — DooD | Bind socket của Ubuntu guest vào cùng path, thêm supplementary group bằng GID thực tế | Runner truy cập daemon của guest; xem [run thành công #51778126740](https://github.com/ng-trng-phcc/md05_ss08_bai_01/actions/runs/51778126740) |

**Nguyên nhân đã xác nhận:** Docker CLI có trong runner, nhưng `/var/run/docker.sock` không tồn tại bên trong container legacy; daemon guest vẫn active và socket host vẫn tồn tại. Chi tiết/run thật ở [báo cáo troubleshooting](docs/troubleshooting-report.md).

## Cấu hình Compose

Bản cuối `docker-compose.yml` phải dùng socket của VM `rikkei-ci-runner`, không phải workstation hay VM monitoring:

```yaml
    group_add:
      - "${DOCKER_SOCKET_GID}"
    volumes:
      - runner-state:/runner-state
      - type: bind
        source: /var/run/docker.sock
        target: /var/run/docker.sock
        bind:
          create_host_path: false
```

`docs/legacy/docker-compose.yml` giữ cấu hình ban đầu thiếu socket. GID lấy tại guest bằng `stat -c '%g' /var/run/docker.sock`; không giả định GID trong image bằng GID host. Sau thay đổi mount, cần `docker compose up -d --force-recreate runner`; chỉ `restart` không áp dụng bind mount mới cho container cũ.

## Đăng ký và chạy an toàn

1. Giữ repository PRIVATE khi runner có quyền truy cập Docker.
2. Trên guest, lấy short-lived token repository-scoped qua GitHub API; truyền kín qua biến môi trường, không lưu trong Git, Dockerfile, `.env` hoặc workflow.
3. Chạy `scripts/register-runner.sh`; trạng thái đăng ký tối thiểu nằm trong named volume `rikkei-ss08-bai01-runner-state`.
4. Chỉ tin workflow push lên `main`; không cấu hình PR/fork, `pull_request_target`, dispatch tùy ý hay runner cấp account.
5. Chỉ deregister sau khi final HEAD workflow đã thành công; dùng repository removal token và `scripts/remove-runner.sh`.

Không dùng privileged mode, Docker-in-Docker, TCP daemon, hoặc chmod mở socket. Runner chạy non-root, nhưng việc này **không** làm quyền socket trở nên hạn chế. Với daemon rootful, khả năng gọi Docker API có thể tạo container mount filesystem host và tương đương quyền kiểm soát/root trên Docker host. Bind mount read-only cũng không khiến Docker API thành read-only.

Vì vậy runner được đặt trong VM dùng riêng, không phải `rikkei-staging` hoặc workstation. VM không chia sẻ filesystem host, không forward SSH agent, SSH chỉ bind loopback, NAT chỉ cho outbound; VM được giữ lại nhưng tắt sau bài để tái sử dụng.

## DooD và DinD

- **DooD (Docker-outside-of-Docker):** Docker CLI ở runner gửi request qua socket bind mount tới `dockerd` chạy trên Ubuntu guest. Image và container CI được tạo bởi daemon guest.
- **DinD (Docker-in-Docker):** một daemon riêng chạy bên trong container/service khác. Bài này không dùng DinD và không chạy `dockerd` trong runner.

Kiểm tra daemon host, socket, runner ID, Compose mount và `docker info` trong runner bằng `scripts/verify.sh`.

## CI và bằng chứng

Workflow `.github/workflows/ci.yml` chỉ chạy `push` vào `main`, yêu cầu đủ label `self-hosted`, `linux`, `x64`, `rikkei-ss08-bai01` và quyền token `contents: read`. Nó checkout không lưu credential, inspect runner, chạy `docker info`, build fixture, in marker `SS08 Exercise 01 Docker build successful`, rồi xóa đúng image có SHA của commit.

- Lịch sử lỗi: [GitHub Actions #51777357161](https://github.com/ng-trng-phcc/md05_ss08_bai_01/actions/runs/51777357161)
- Lịch sử thành công: [GitHub Actions #51778126740](https://github.com/ng-trng-phcc/md05_ss08_bai_01/actions/runs/51778126740)
- Ảnh minh họa: `homework/session_08/exercise_01/01_self_hosted_runner_online.png` … `08_ci_run_history.png` (capture thực tế, không chứa token/credential)
- Lệnh theo thứ tự: [linux_commands.txt](homework/session_08/exercise_01/linux_commands.txt)
- Phân tích chi tiết: [troubleshooting-report.md](docs/troubleshooting-report.md)
- Rủi ro và kiểm soát: [runner-security.md](docs/runner-security.md)
- VM được giữ lại, cách restart/register mới: [vm-provisioning.md](docs/vm-provisioning.md).
- SHA-256 của tám ảnh: [SHA256SUMS](homework/session_08/exercise_01/SHA256SUMS); chạy `sha256sum -c SHA256SUMS` tại thư mục evidence.

### Evidence thật (workspace 9)

![Runner online/idle trên GitHub](homework/session_08/exercise_01/01_self_hosted_runner_online.png)
![Lỗi remote do thiếu socket](homework/session_08/exercise_01/02_docker_daemon_connection_failure.png)
![Daemon guest đang hoạt động](homework/session_08/exercise_01/03_host_docker_daemon_running.png)
![Compose bind mount và supplementary group](homework/session_08/exercise_01/04_docker_socket_bind_mount.png)
![Docker info bên trong runner](homework/session_08/exercise_01/05_runner_docker_info_success.png)
![Workflow thành công trên runner riêng](homework/session_08/exercise_01/06_github_actions_success.png)
![Build và chạy test fixture thành công — ảnh chính](homework/session_08/exercise_01/07_docker_build_success.png)
![Lịch sử run thất bại và thành công](homework/session_08/exercise_01/08_ci_run_history.png)

## Tái tạo

Trên một Ubuntu 24.04 Docker host riêng: cài Docker Engine và Compose plugin theo tài liệu Docker; kiểm tra `sudo systemctl is-active docker`, `sudo docker info`, `sudo stat /var/run/docker.sock`; clone repo; lấy token repository-scoped; kiểm tra `DOCKER_SOCKET_GID`; build runner image có runner version/checksum đã pin; deploy bằng Compose. Để tái hiện failure dùng `docs/legacy/docker-compose.yml` (không mount socket) trong lab riêng, xác minh daemon host vẫn khỏe, rồi áp dụng mount và recreate. Không thay Compose của runner online khi đang chạy job.

Trên môi trường bài tập, chạy `bash scripts/start-vm.sh` trên workstation, rồi `ssh rikkei-ci-runner`. Đây là QEMU/KVM user-owned với user-mode NAT (không phải libvirt NAT): host không có sudo non-interactive nên không thay đổi system libvirt. SSH alias dùng key riêng và chỉ loopback port `2228`; autostart không được cấu hình. Sau khi VM lên, kiểm tra Docker; lấy token mới và đăng ký runner lại. Token đăng ký cũ hết hạn sau thời gian ngắn và không được lưu. Xem hướng dẫn provisioning cho lệnh đầy đủ.

Sau khi thu thập evidence, runner được deregister và trạng thái xác thực bị xóa; đây là cleanup an toàn sau triển khai thành công, không phải deployment failure. Repo giữ PRIVATE; instructor access/public visibility cần quyết định thủ công.
