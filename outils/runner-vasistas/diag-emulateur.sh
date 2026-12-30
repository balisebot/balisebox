#!/usr/bin/env bash
# Diagnostic lecture seule de l'emulateur Android de la CI Vasistas sur tranoserver.
# Ne modifie rien, ne demande pas de mot de passe, tient en un ecran.
set +e
echo "=== DIAG EMULATEUR VASISTAS $(date '+%F %T') sur $(hostname) ==="
echo "-- charge et memoire --"
uptime
free -h | head -3
echo "coeurs: $(nproc)"
echo "-- KVM --"
ls -l /dev/kvm 2>&1
id
getent group kvm
echo "-- processus runner et gros consommateurs --"
ps -eo user,pid,%cpu,%mem,comm --sort=-%mem | head -8
ps aux | grep -i "[R]unner.Listener" | head -2
echo "-- VM Home Assistant et disque --"
command -v virsh >/dev/null && virsh list --all 2>&1 | head -6
df -h / | tail -1
echo "-- AVD trouves --"
for ini in "$HOME"/.android/avd/*.ini; do
  [ -f "$ini" ] || continue
  echo "$ini"
  avd_dir=$(sed -n 's/^path=//p' "$ini")
  grep -E "^(hw.ramSize|hw.cpu.ncore|disk.dataPartition.size|image.sysdir|abi.type|hw.gpu)" "$avd_dir/config.ini" 2>/dev/null
done
for cfg in /home/*/.android/avd/*.avd/config.ini; do
  [ -f "$cfg" ] || continue
  echo "$cfg"
  grep -E "^(hw.ramSize|hw.cpu.ncore|disk.dataPartition.size|abi.type|hw.gpu)" "$cfg" 2>/dev/null
done
echo "-- acceleration emulateur --"
for emu in "$ANDROID_HOME/emulator/emulator" "$HOME/Android/Sdk/emulator/emulator" /opt/android-sdk/emulator/emulator; do
  [ -x "$emu" ] && "$emu" -accel-check 2>&1 | head -4 && break
done
echo "-- OOM ou kills recents du noyau --"
journalctl -k --since "-2 days" --no-pager 2>/dev/null | grep -iE "oom|killed process|out of memory" | tail -5
echo "(rien au-dessus = pas de OOM visible sans sudo)"
echo "=== FIN DIAG ==="
