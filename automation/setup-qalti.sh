#!/usr/bin/env bash
#
# Qalti セットアップ + 前提条件チェック
#
# 使い方:  bash automation/setup-qalti.sh
#
# このスクリプトは Mac 上で実行してください。
# Linux / クラウド環境では動きません（Qalti は macOS ネイティブアプリです）。

set -uo pipefail

QALTI_APP="/Applications/Qalti.app"
QALTI_CLI="$QALTI_APP/Contents/MacOS/Qalti"
QALTI_SCHEDULER="$QALTI_APP/Contents/Resources/QaltiScheduler"
DMG_URL="https://app.qalti.com/releases/Qalti.dmg"

ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1"; }

fail=0

echo
echo "=== 1. 前提条件チェック ==="

# --- macOS か ---
if [[ "$(uname -s)" != "Darwin" ]]; then
  bad "macOS ではありません（$(uname -s)）。Qalti は Mac でしか動きません。"
  exit 1
fi
ok "macOS $(sw_vers -productVersion)"

# --- Xcode ---
if xcodebuild -version >/dev/null 2>&1; then
  xcode_ver="$(xcodebuild -version | head -1 | awk '{print $2}')"
  # 16.4 以上が必要（ソースからビルドする場合）
  if [[ "$(printf '%s\n16.4\n' "$xcode_ver" | sort -V | head -1)" == "16.4" ]]; then
    ok "Xcode $xcode_ver"
  else
    warn "Xcode $xcode_ver（ソースからビルドするなら 16.4 以上が必要。配布版 .dmg を使うなら不問）"
  fi
else
  warn "Xcode が見つかりません。実機操作には Xcode と開発者ツールが必要です。"
  fail=1
fi

# --- Python ---
if command -v python3 >/dev/null 2>&1; then
  ok "$(python3 --version)"
else
  bad "python3 が見つかりません"
  fail=1
fi

# --- OpenRouter APIキー ---
if [[ -n "${OPENROUTER_API_KEY:-}" ]]; then
  ok "OPENROUTER_API_KEY が設定済み（末尾 ...${OPENROUTER_API_KEY: -4}）"
else
  bad "OPENROUTER_API_KEY が未設定です"
  echo "      Qalti は画面の判断に LLM を使うため、OpenRouter のAPIキーが必須です（従量課金）。"
  echo "      https://openrouter.ai/keys で取得し、次を実行してください:"
  echo "        export OPENROUTER_API_KEY='sk-or-v1-...'"
  fail=1
fi

echo
echo "=== 2. 接続中の iPhone を検出 ==="

if xcrun xctrace list devices >/dev/null 2>&1; then
  # Simulator セクションより前 = 実機
  devices="$(xcrun xctrace list devices 2>/dev/null \
             | sed -n '/^== Devices ==/,/^== /p' \
             | grep -E '\([0-9A-Fa-f-]{8,}\)' || true)"
  if [[ -n "$devices" ]]; then
    echo "$devices" | while IFS= read -r line; do ok "$line"; done
    echo
    echo "  UDID は上の括弧内の文字列です。次のように控えてください:"
    echo "    export REAL_DEVICE_UDID='00008030-000XXXXXXXXXXXXX'"
  else
    warn "実機が検出されませんでした。"
    echo "      確認: USBで接続 / iPhoneで「このコンピュータを信頼」 / 設定>プライバシーとセキュリティ>デベロッパモード をオン"
    fail=1
  fi
else
  warn "xcrun xctrace が使えません（Xcode未導入の可能性）"
  fail=1
fi

echo
echo "=== 3. Qalti のインストール ==="

if [[ -x "$QALTI_CLI" ]]; then
  ok "インストール済み: $QALTI_APP"
else
  echo "  Qalti.dmg をダウンロードしてインストールします..."
  tmp="$(mktemp -d)"
  if curl -fL -o "$tmp/Qalti.dmg" "$DMG_URL"; then
    hdiutil attach "$tmp/Qalti.dmg" -nobrowse -quiet -mountpoint /Volumes/Qalti \
      && cp -R /Volumes/Qalti/Qalti.app "$QALTI_APP" \
      && hdiutil detach /Volumes/Qalti -quiet
    if [[ -x "$QALTI_CLI" ]]; then
      ok "インストール完了: $QALTI_APP"
    else
      bad "インストールに失敗しました"
      fail=1
    fi
  else
    bad "ダウンロードに失敗しました（$DMG_URL）"
    echo "      ソースからビルドする場合: git clone https://github.com/qalti/qalti && cd qalti && make first-run"
    fail=1
  fi
  rm -rf "$tmp"
fi

echo
echo "=== 4. CLI のフラグを確認 ==="
echo
echo "  ※ 本リポジトリの実行例は Qalti の CI 定義から採取したものです。"
echo "     バージョンによりフラグが変わるため、必ず下記 --help で最新の正解を確認してください。"
echo

if [[ -x "$QALTI_CLI" ]]; then
  echo "--- Qalti cli --help ---"
  "$QALTI_CLI" cli --help 2>&1 | sed 's/^/  /'
  echo
  echo "--- QaltiScheduler --help ---"
  "$QALTI_SCHEDULER" --help 2>&1 | sed 's/^/  /'
fi

echo
if [[ "$fail" -eq 0 ]]; then
  echo "=== 準備完了 ==="
  echo "次に automation/README.md の「実行する」を参照してください。"
else
  echo "=== 未解決の項目があります（上の ✗ / ! を確認してください）==="
fi
exit "$fail"
