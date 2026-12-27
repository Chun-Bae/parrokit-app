#!/bin/bash
# 시뮬레이터 Dead 캐시(지워진 앱 컨테이너 찌꺼기)를 기기별로 잰다.
# 설치를 반복하면 여기 쌓여서 맥 디스크를 다 먹는다(2026-11-14: 67GB, 11-16: 78GB).
# 켜져 있는 기기는 BOOTED로 표시한다. 켜진 기기의 Dead는 끄고 지워야 한다.

booted=$(xcrun simctl list devices booted | grep -o '[0-9A-F-]\{36\}' | tr '\n' ' ')
echo "free_space=$(df -h / | tail -1 | awk '{print $4}')"
for dir in ~/Library/Developer/CoreSimulator/Devices/*/data/Library/Caches/com.apple.containermanagerd/Dead; do
  [ -d "$dir" ] || continue
  udid=$(echo "$dir" | sed -E 's#.*/Devices/([^/]+)/.*#\1#')
  size=$(du -sk "$dir" 2>/dev/null | awk '{printf "%.1f", $1/1048576}')
  state="shutdown"
  case " $booted " in *" $udid "*) state="BOOTED";; esac
  echo "device=$udid state=$state dead_gb=$size"
done

# --- 안드로이드 (2026-12-24, 사용자 요청) ---
# 에뮬레이터는 앱을 다시 깔아도 iOS처럼 찌꺼기가 쌓이지 않는다(앱을 그 자리에
# 덮어쓴다). 맥에서 커지는 것은 빌드 도구 Gradle의 캐시(~/.gradle)다.
# ~/.gradle 재기는 1분쯤 걸려서 하루에 한 번만 재고 적어 둔 값을 보여 준다.
guard_cache=~/Library/Caches/parrokit-disk-guard
mkdir -p "$guard_cache"
gradle_file="$guard_cache/gradle_sizes"
if [ -d ~/.gradle ]; then
  if [ ! -s "$gradle_file" ] || [ -n "$(find "$gradle_file" -mmin +1380 2>/dev/null)" ]; then
    du -k -d 2 ~/.gradle 2>/dev/null | sort -rn | head -6 |
      awk -v home="$HOME" '{ sub(home, "~", $2); printf "android_gradle path=%s gb=%.1f\n", $2, $1/1048576 }' \
      > "$gradle_file.tmp" && mv "$gradle_file.tmp" "$gradle_file"
  fi
  echo "android_gradle_measured=$(date -r "$gradle_file" '+%m-%d %H:%M')"
  cat "$gradle_file"
  # 빌드가 도는 중이면 Gradle 캐시를 건드리면 안 된다.
  if pgrep -f "GradleWrapperMain" >/dev/null; then
    echo "android_gradle_build_running=yes"
  else
    echo "android_gradle_build_running=no"
  fi
fi

# 에뮬레이터 기기 파일. 안쪽 저장 공간 크기만큼만 커진다.
for avd in ~/.android/avd/*.avd; do
  [ -d "$avd" ] || continue
  echo "android_avd=$(basename "$avd" .avd) gb=$(du -sk "$avd" 2>/dev/null | awk '{printf "%.1f", $1/1048576}')"
done

# 켜져 있는 에뮬레이터의 안쪽 여유 공간. 모자라면 앱 설치가 실패한다.
# 에뮬레이터가 꺼져 있으면 adb를 깨우지 않는다. 응답이 없으면 10초 뒤에 그만둔다.
adb=~/Library/Android/sdk/platform-tools/adb
if [ -x "$adb" ] && pgrep -f "qemu-system" >/dev/null; then
  for serial in $(perl -e 'alarm 10; exec @ARGV' "$adb" devices 2>/dev/null | awk 'NR>1 && $2=="device" {print $1}'); do
    free_mb=$(perl -e 'alarm 10; exec @ARGV' "$adb" -s "$serial" shell df -k /data 2>/dev/null | tail -1 | awk '{printf "%d", $4/1024}')
    echo "android_emulator=$serial data_free_mb=${free_mb:-unknown}"
  done
fi
