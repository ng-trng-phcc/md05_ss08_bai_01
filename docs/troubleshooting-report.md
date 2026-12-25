# Báo cáo troubleshooting — Docker socket cho self-hosted runner

> Các kết quả dưới đây dựa trên GitHub Actions và runtime thực tế. Ảnh minh chứng tham chiếu fix commit; final-submission run được ghi trong Release sau khi commit cuối được tạo để không tạo vòng lặp evidence/commit.

## Bối cảnh

Runner container dùng GitHub Actions runner Linux x64 phiên bản `2.339.1`, user non-root `runner` (UID 10001), Docker CLI, không chạy `dockerd`. Compose project `rikkei-ss08-bai01`; runner repository-scoped tên `rikkei-ss08-bai01-runner`, custom label `rikkei-ss08-bai01`. Docker host là VM Ubuntu 24.04.5 `rikkei-ci-runner`, tách biệt workstation và `rikkei-staging`.

## Stage A — reproduction

- Commit: `a9a5a4ac9bd0e04784ff729d3de893d5530b6552`
- Workflow run ID / URL: `51777357161` / `https://github.com/ng-trng-phcc/md05_ss08_bai_01/actions/runs/51777357161`
- Runner online/label: repository runner ID `2`, name `rikkei-ss08-bai01-runner`, labels `self-hosted`, `Linux`, `X64`, `rikkei-ss08-bai01`, version `2.339.1`
- Kết quả: checkout và inspect thành công; `Verify Docker daemon connection` thất bại; các bước sau bị skip.
- Diagnostic nguyên văn từ `gh run view RUN_ID --log-failed`:

```text
failed to connect to the docker API at unix:///var/run/docker.sock; check if the path is correct and if the daemon is running: dial unix /var/run/docker.sock: connect: no such file or directory
```

### Phân biệt giả thuyết

Docker CLI tồn tại hay không được kiểm tra bằng `docker --version`. Trạng thái daemon host được xác minh độc lập bằng `sudo systemctl is-active docker`, `sudo stat /var/run/docker.sock`, `sudo test -S /var/run/docker.sock`, và `sudo docker info`. Trong container kiểm tra `id`, `test -S /var/run/docker.sock`, `docker context show`, `DOCKER_HOST`, và `docker info`.

**Root cause đã xác nhận:** Docker CLI có trong runner, context là `default`, `DOCKER_HOST` unset, host guest có daemon active và `/var/run/docker.sock` tồn tại, nhưng socket không xuất hiện trong runner container vì legacy Compose không khai báo bind mount. Đây không phải lỗi daemon dừng, thiếu CLI hay sai endpoint.

## Stage B — socket integration

GID guest thực tế: `988`; socket metadata: `type=socket owner=root group=docker gid=988 mode=660 path=/var/run/docker.sock`.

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

Container ID trước recreate: `71a3b8b83ba409117417a6dcbf28ee3e494232b62a4c1b4d495252e8ad250fee`; ngay sau recreate: `ea673c4af8f00a7ec2e03f243421a6dda3b7179602a669be5cab0e3fbf5897d7`. Compose inspect xác nhận bind source/destination `/var/run/docker.sock`, `group_add=["988"]`, user `runner:runner`, không privileged. Process inspection thấy `dockerd` trên guest PID `3071`, trong process namespace runner không có process `dockerd`.

## Stage C — remote CI

- Fix commit: `e2480717a0629f2e44f0d34587f4bb4adb226219`
- Fix workflow run ID / URL: `51778126740` / `https://github.com/ng-trng-phcc/md05_ss08_bai_01/actions/runs/51778126740`
- Commit/run trong ảnh: fix commit/run ở trên. Final-submission SHA và run URL: xem [Release ss08-bai-01](https://github.com/ng-trng-phcc/md05_ss08_bai_01/releases/tag/ss08-bai-01), được ghi sau khi commit cuối và CI tương ứng hoàn tất; không gán nhầm fix commit thành final-submission HEAD.
- Runner thực thi / labels: runner ID `3`, `rikkei-ss08-bai01-runner`, labels `self-hosted`, `Linux`, `X64`, `rikkei-ss08-bai01`; job log hostname `ea673c4af8f0`, UID/GID `10001`, supplementary GID `988`.
- Checkout, inspect, `docker info`, `docker build`, `docker run`, image cleanup: workflow run `51778126740` ghi nhận tất cả các bước `success`.
- Marker container output: `SS08 Exercise 01 Docker build successful`.

Không báo PASS nếu chưa có log remote thật chứng minh lỗi ban đầu và build chạy thành công trên runner được label cụ thể nhắm tới.

### Sự cố triển khai phụ đã quan sát (không phải root cause bài socket)

- Lệnh Compose chạy trực tiếp bằng guest admin ban đầu gặp permission denied vì user không thuộc docker group; control scripts chuyển sang `sudo -n docker`, không chmod socket.
- Script được copy thiếu executable bit; đã thêm mode và dùng `bash` khi cần. Đây không phải lỗi Docker daemon của workflow.
- Sau recreate, runner session cũ chưa đóng do default `run.sh` không trap SIGTERM. Đã remove registration ID `2` bằng `config.sh remove`, xác minh registry rỗng, đăng ký lại cùng tên/label thành ID `3` (không để duplicate), sau đó queued run nhận job và thành công.
- Một one-off removal thử nghiệm thiếu `--entrypoint bash` đã vô tình chạy runner entrypoint. Chỉ container tạm thuộc bài được stop/remove; procedure cuối dùng explicit entrypoint.
- Compose cuối có `init: true`, `stop_grace_period: 60s`, `RUNNER_MANUALLY_TRAP_SIG=1`. Test idle stop/restart cho exit `143`, log `Exiting runner...`/listener exit `0`, không còn forced kill `137`.
- Container sau hardening: `3fefcd635682a73a7aa2ce5a18b49e60d5195a4e014c70f2bd70c0718e9457bd`. Client guest và runner đều thấy daemon ID `256fb1a1-4360-48eb-8958-13a79a2ccb94`, name `rikkei-ci-runner`. Không có `dockerd` trong runner process namespace.
- Test fixture dùng Alpine `3.23.3` đã pull/build thực tế; digest quan sát được pin trong source cuối. Build có legacy-builder deprecation warning do image chỉ cài Docker CLI; warning không làm fail và không bị suppress. Không nhầm warning với sự cố socket.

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
