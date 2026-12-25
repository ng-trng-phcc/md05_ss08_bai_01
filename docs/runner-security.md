# Bảo mật self-hosted runner

- Repository giữ PRIVATE và chỉ nhận workflow push đáng tin cậy vào `main`. Không dùng external PR/fork, `pull_request_target`, repository dispatch tùy ý hoặc runner org/account-wide.
- Workflow giới hạn token `contents: read`; checkout đặt `persist-credentials: false`.
- Runner được tạo trong Ubuntu guest riêng; không đụng `rikkei-staging` hay Docker workstation. Guest NAT outbound, SSH loopback-forward, không host filesystem passthrough, không SSH agent forwarding.
- Runner container non-root, không `privileged`, không capability bổ sung, không dockerd lồng nhau, không Docker TCP endpoint. Socket GID được xác minh và truyền qua `group_add`; không thay mode socket.
- **Rủi ro chính:** quyền gọi API qua `/var/run/docker.sock` trên daemon rootful có thể cho phép tạo container đặc quyền hoặc mount host paths; Docker group/socket thường tương đương quyền root trên Docker host. UID non-root và mount option `:ro` không biến API thành API chỉ đọc. Người có thể thay workflow trên nhánh trusted cũng có thể khai thác quyền này.
- Runner registration token ngắn hạn, repository-scoped, chỉ truyền lúc đăng ký; không commit token/PAT/credential state. Sau workflow cuối thành công, runner được remove khỏi GitHub và VM được shutdown nhưng giữ lại.
- Không cho rằng snapshot/cô lập VM thay thế patching. Cập nhật Ubuntu/runner định kỳ trước khi dùng lại.
