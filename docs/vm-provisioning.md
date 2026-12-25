# VM lab riêng: khởi tạo và tái sử dụng

## Thực tế môi trường

- Workstation: openSUSE Tumbleweed `20261120`, Xeon E-2176M, 12 logical CPUs, 15 GiB RAM; preflight có khoảng 5.1 GiB MemAvailable và 347 GiB disk trống.
- `sudo -n true` trên workstation yêu cầu password. Để không đổi cấu hình libvirt dùng chung, bài dùng QEMU/KVM thuộc user với user-mode NAT thay cho libvirt NAT. Đây là khác biệt có chủ ý so với cấu hình gợi ý; VM vẫn cô lập và không dùng host filesystem passthrough.
- VM `rikkei-ci-runner`: Ubuntu 24.04.5 LTS, 2 vCPU, 2048 MiB, QCOW2 overlay 20 GiB, guest IP `10.0.2.15`, chỉ SSH qua `127.0.0.1:2228`. Không có systemd/libvirt autostart entry.
- VM monitoring `rikkei-staging` không bị khởi động hoặc thay đổi. Không mount socket Docker của workstation hoặc monitoring VM.
- Disk và cloud-init nằm ngoài repository: `~/.local/share/ri-ci-runner-vm/`. Cloud image SHA-256 đã kiểm tra: `8b30889c4dd7210ebb9a875fb57ea0a678064afcbeea2c73fc921352dacf8757`.
- Key riêng `~/.ssh/id_ed25519_rikkei_ci_runner`, tài khoản guest `runneradmin`, SSH alias `rikkei-ci-runner`; không agent forwarding. Không chia sẻ private key trong Git.

## Provision lại từ đầu (chỉ VM mới)

Tải Canonical Noble amd64 cloud image và manifest SHA256SUMS qua HTTPS, kiểm tra checksum. Tạo key SSH mới, cloud-init có user admin riêng, `lock_passwd: true`, `ssh_pwauth: false`, public key, sudo chỉ trong guest. Tạo NoCloud ISO bằng `xorriso`; tạo QCOW2 overlay bằng `qemu-img create -f qcow2 -F qcow2 -b "$BASE" "$DISK" 20G`. Lần boot đầu thêm `-drive file="$SEED",media=cdrom,readonly=on` vào lệnh trong `scripts/start-vm.sh`. Không copy credential/PAT/SSH agent vào guest.

Trong guest cài Docker theo official apt repository của Docker; chỉ install Docker CLI trong runner image. Guest admin điều khiển Docker bằng `sudo -n docker`; không thêm user workstation vào docker group. Socket đã quan sát `root:docker`, GID `988`, mode `660`.

## Khởi động lại VM được giữ sau bài

```bash
cd /home/white_ember/DevOps-Lab/md05_ss08_bai_01
bash scripts/start-vm.sh
ssh rikkei-ci-runner 'hostname; sudo systemctl is-active docker; sudo docker info'
```

Script chỉ khởi động disk hiện có, không tạo lại/xóa VM và không gắn cloud-init ISO sau bootstrap. Kiểm tra lại RAM trước khi chạy đồng thời các bài khác.

Copy source bằng `tar --exclude=.git` qua `scp` hoặc `rsync` vào `~/md05_ss08_bai_01` trên guest. Tại đó tạo `.env` với GID thực tế:

```bash
printf 'DOCKER_SOCKET_GID=%s\n' "$(stat -c '%g' /var/run/docker.sock)" > .env
sudo docker compose config -q
```

Lấy registration token mới ở workstation (GitHub CLI vẫn auth account `ng-trng-phcc`) và stream qua SSH, không in token:

```bash
set +x
token="$(gh api --method POST repos/ng-trng-phcc/md05_ss08_bai_01/actions/runners/registration-token --jq .token)"
printf '%s\n' "$token" | ssh rikkei-ci-runner \
  'IFS= read -r RUNNER_TOKEN; export RUNNER_TOKEN; cd ~/md05_ss08_bai_01; bash scripts/register-runner.sh'
unset token
```

Runner credential state chỉ ở named volume `rikkei-ss08-bai01-runner-state` trong guest, ngoài source workspace. Với việc đăng ký cho bài kế tiếp, cập nhật repo/name/label/project theo yêu cầu bài đó; không dùng nhầm runner label.

## Cleanup sau final HEAD CI

Chờ không có job queued/in_progress. Lấy removal token qua cùng API repo với endpoint `remove-token`, stream qua SSH tới biến `RUNNER_REMOVE_TOKEN`, chạy `bash scripts/remove-runner.sh`. Script stop runner, gọi `config.sh remove` bằng one-off container có `--entrypoint bash`, rồi compose down. Kiểm tra runner list GitHub bằng API phải rỗng; xóa đúng state volume của bài để loại bỏ credential, work và diagnostics cũ. Không dùng global prune. Shutdown guest bằng `ssh rikkei-ci-runner 'sudo shutdown -h now'`; giữ QCOW2/base image và key riêng cho lần sau, không bật autostart.
