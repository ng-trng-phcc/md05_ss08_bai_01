#!/usr/bin/env bash
# Physical openSUSE workstation only. No host Docker socket is used.
set -Eeuo pipefail

vm_dir="${RIKKEI_CI_VM_DIR:-$HOME/.local/share/ri-ci-runner-vm}"
disk="$vm_dir/rikkei-ci-runner.qcow2"
test -f "$disk"
if [[ -s "$vm_dir/qemu.pid" ]] && kill -0 "$(cat "$vm_dir/qemu.pid")" 2>/dev/null; then
  echo 'Assignment VM is already running.' >&2
  exit 1
fi
available_kib=$(awk '/MemAvailable:/ {print $2}' /proc/meminfo)
if (( available_kib < 3145728 )); then
  echo 'At least 3 GiB available host RAM is required before starting the 2 GiB guest.' >&2
  exit 1
fi
if ss -H -ltn 'sport = :2228' | grep -q .; then
  echo 'Loopback SSH port 2228 is already in use; refusing to interfere.' >&2
  exit 1
fi

qemu-system-x86_64 \
  -name rikkei-ci-runner -machine accel=kvm -cpu host -smp 2 -m 2048 \
  -drive "file=$disk,if=virtio,format=qcow2" \
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2228-:22 \
  -device virtio-net-pci,netdev=net0 \
  -display none -serial "file:$vm_dir/serial.log" -monitor none \
  -daemonize -pidfile "$vm_dir/qemu.pid"
echo 'Started rikkei-ci-runner. Connect with: ssh rikkei-ci-runner'
