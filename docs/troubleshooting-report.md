# Báo cáo troubleshooting — Docker socket cho self-hosted runner

> Bản này được cập nhật bằng log/run thực tế. Không thay placeholder bằng giá trị suy đoán. Kết quả kỳ vọng không được ghi như kết quả quan sát.

## Bối cảnh

Runner container dùng GitHub Actions runner Linux x64 phiên bản `2.339.1`, user non-root `runner` (UID 10001), Docker CLI, không chạy `dockerd`. Compose project `rikkei-ss08-bai01`; runner repository-scoped dự kiến tên `rikkei-ss08-bai01-runner`, custom label `rikkei-ss08-bai01`. Docker host là VM Ubuntu 24.04 `rikkei-ci-runner`, tách biệt workstation và `rikkei-staging`.

## Stage A — reproduction

- Commit: `ACTUAL_FAILURE_COMMIT_SHA`
- Workflow run ID / URL: `ACTUAL_FAILED_RUN_ID` / `ACTUAL_FAILED_RUN_URL`
- Runner online/label: `RECORD_ACTUAL_RUNNER_STATE`
- Kết quả: `RECORD_ACTUAL_STEP_RESULTS`
- Diagnostic nguyên văn từ `gh run view RUN_ID --log-failed`:

```text
PASTE_ACTUAL_GITHUB_LOG_DIAGNOSTIC
```

### Phân biệt giả thuyết

Docker CLI tồn tại hay không được kiểm tra bằng `docker --version`. Trạng thái daemon host được xác minh độc lập bằng `sudo systemctl is-active docker`, `sudo stat /var/run/docker.sock`, `sudo test -S /var/run/docker.sock`, và `sudo docker info`. Trong container kiểm tra `id`, `test -S /var/run/docker.sock`, `docker context show`, `DOCKER_HOST`, và `docker info`.

**Root cause chỉ được xác nhận sau các phép kiểm tra trên:** `RECORD_ACTUAL_ROOT_CAUSE`. Nếu socket không tồn tại trong container nhưng host daemon khỏe và CLI dùng context mặc định Unix socket, nguyên nhân là thiếu socket bind mount (không phải thiếu CLI hoặc daemon dừng).

## Stage B — socket integration

GID guest thực tế: `RECORD_ACTUAL_DOCKER_SOCKET_GID`; socket metadata: `RECORD_ACTUAL_SOCKET_OWNER_GROUP_MODE`.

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

Sau đổi volumes Compose phải recreate service (không chỉ restart). Ghi container ID cũ/mới, kết quả `docker compose config -q`, socket `stat`/`test -S`, group list, `docker version`, `docker info`, `docker ps`; không lưu runner credential state vào Git.

## Stage C — remote CI

- Fix commit: `ACTUAL_FIX_COMMIT_SHA`
- Fix workflow run ID / URL: `ACTUAL_FIX_RUN_ID` / `ACTUAL_FIX_RUN_URL`
- Final HEAD commit: `ACTUAL_FINAL_HEAD_SHA`
- Final workflow run ID / URL: `ACTUAL_FINAL_RUN_ID` / `ACTUAL_FINAL_RUN_URL`
- Runner thực thi / labels: `RECORD_ACTUAL_RUNNER_IDENTITY`
- Checkout, inspect, `docker info`, `docker build`, `docker run`, image cleanup: `RECORD_ACTUAL_RESULTS`
- Marker container output: `RECORD_ACTUAL_MARKER`

Không báo PASS nếu chưa có log remote thật chứng minh lỗi ban đầu và build chạy thành công trên runner được label cụ thể nhắm tới.

## Mô hình và rủi ro

DooD đặt CLI trong runner, daemon trên Ubuntu guest và kết nối qua Unix socket guest được bind mount vào runner. DinD chạy daemon riêng bên trong container; không dùng ở đây. `group_add` dùng numeric GID thực tế của socket để runner non-root có quyền truy cập, không sửa mode global.

Quyền Docker API trên daemon rootful có thể điều khiển host; bind mount socket `:ro` chỉ áp quyền filesystem của mount, không tạo API Docker read-only. Private repo và push-main policy giảm bề mặt nhưng không làm runner an toàn với code không tin cậy. Vì thế VM riêng, không ingress, không host share/agent forwarding, và deregister sau bài.

## Tài liệu tham khảo chính thức

- [Docker Engine Ubuntu](https://docs.docker.com/engine/install/ubuntu/)
- [Docker Linux post-install](https://docs.docker.com/engine/install/linux-postinstall/)
- [Docker Engine security](https://docs.docker.com/engine/security/)
- [Docker bind mounts](https://docs.docker.com/engine/storage/bind-mounts/)
- [dockerd reference](https://docs.docker.com/reference/cli/dockerd/)
- [GitHub add self-hosted runner](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/add-runners)
- [Self-hosted runner reference](https://docs.github.com/en/actions/reference/runners/self-hosted-runners)
- [Runner REST API](https://docs.github.com/en/rest/actions/self-hosted-runners)
- [Remove self-hosted runner](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/remove-runners)
