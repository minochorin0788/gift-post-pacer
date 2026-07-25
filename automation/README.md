# iPhone 実機自動テスト（Qalti）

[Qalti](https://github.com/qalti/qalti) を使って、Gift Post Pacer を **実機の iPhone 上で自動操作して検証する**ための一式です。

Qalti は画面をスクリーンショットで見て LLM が次の操作を判断する「知覚→行動」ループ型のエージェントです。アプリのソースコードにフックを入れる必要がなく、テストは平易な英語で書きます。

---

## 重要：これはどこで動くのか

**Mac が必須です。** クラウド上の Linux コンテナ（Claude Code on the web のセッション環境など）では動きません。Qalti は `/Applications/Qalti.app` にインストールする macOS ネイティブアプリで、iPhone は USB で Mac に物理接続されている必要があります。

| 必要なもの | 内容 |
|---|---|
| Mac | macOS。Qalti 本体の動作環境 |
| Xcode | 実機接続・UDID 取得に必要（ソースからビルドするなら 16.4 以上） |
| iPhone 実機 | USB 接続 +「このコンピュータを信頼」+ デベロッパモード オン |
| OpenRouter APIキー | **必須・従量課金**。画面判断に LLM を使うため。GPT-5 / GPT-4.1 / Claude / Gemini / Grok 対応 |
| Python 3.x | Qalti の内部スクリプト用 |

つまり「iPhone 単体で勝手に動く」自動化ではありません。**Mac に繋がれている間だけ**動きます。

---

## セットアップ

Mac のターミナルで、このリポジトリのルートから実行してください。

```bash
export OPENROUTER_API_KEY='sk-or-v1-...'   # https://openrouter.ai/keys で取得
bash automation/setup-qalti.sh
```

このスクリプトが行うこと:

1. macOS / Xcode / Python の確認
2. `OPENROUTER_API_KEY` の確認
3. **接続中の iPhone を検出して UDID を表示**
4. Qalti.dmg のダウンロードとインストール
5. `--help` を表示して、**お使いのバージョンでの正確なフラグを確認**

最後の 5 が重要です。下の実行例は Qalti の CI 定義（`.github/workflows/qalti.yml`）から採取した実在の構文ですが、バージョンでフラグが変わり得るため、必ず `--help` の出力を正としてください。

検出された UDID を控えます:

```bash
export REAL_DEVICE_UDID='00008030-000XXXXXXXXXXXXX'
```

---

## テスト対象を用意する

Gift Post Pacer は単一の `index.html` です。iPhone の Safari から開ける URL が必要なので、どちらかを用意してください。

**A. GitHub Pages（おすすめ）**

リポジトリの Settings > Pages で `main` ブランチを公開し、その URL を使います。

```bash
export PACER_URL='https://minochorin0788.github.io/gift-post-pacer/'
```

**B. Mac でローカルサーバを立てて同じ Wi-Fi から見る**

```bash
python3 -m http.server 8000
# Mac の LAN IP を確認
ipconfig getifaddr en0
export PACER_URL='http://192.168.x.x:8000/index.html'
```

---

## 実行する

```bash
/Applications/Qalti.app/Contents/MacOS/Qalti cli \
  automation/tests/pacer_timer_countdown.test \
  --type real \
  --udid "$REAL_DEVICE_UDID" \
  --token "$OPENROUTER_API_KEY"
```

シミュレータで並列実行する場合:

```bash
/Applications/Qalti.app/Contents/Resources/QaltiScheduler \
  --tests "./automation/tests" \
  --device-name "iPhone 16" \
  --os "18.3" \
  --workers 4 \
  --model "gpt-4.1" \
  --token "$OPENROUTER_API_KEY" \
  --allure-dir "./reports/allure"
```

### 未確認の点（要 `--help` 確認）

Qalti の実機実行例は本来 `--app-path` にアプリのビルド ZIP を渡し、それを端末にインストールして操作します。**Gift Post Pacer は Web アプリなのでインストールする .app が存在しません。**

Qalti の公式サンプルには Safari ではなく「設定」アプリを操作する `system_change_appearance.test` があるため、**プリインストール済みのシステムアプリ（＝Safari）は `--app-path` なしで操作できる可能性が高い**のですが、これは確証が取れていません。`--help` で `--app-path` が必須かどうかを確認し、必須なら各テストの1行目を

```
Open URL $PACER_URL
```

から

```
Open Safari
Navigate to $PACER_URL
```

に変えるなど、実際の出力に合わせて調整してください。

なお `$PACER_URL` はシェル変数のプレースホルダです。Qalti が変数展開に対応していない場合は、テストファイル内の `$PACER_URL` を実 URL に置換してから渡してください。

---

## 収録シナリオ

| ファイル | 検証内容 |
|---|---|
| `pacer_timer_countdown.test` | 開始→カウントダウン→一時停止→リセットの状態遷移 |
| `pacer_interval_setting.test` | 間隔設定の反映と、最小30秒への丸め込み |
| `pacer_signal_and_counter.test` | 合図（フラッシュ）の発火と、実施件数カウンタの増加 |

実機で検証する価値が特に高いのは、**シミュレータでは再現しない iOS Safari 固有の挙動**です。

- Wake Lock（画面スリープ防止）が実機で実際に効くか
- Web Audio のチャイムが**消音スイッチ ON でも鳴るか**（iOS は挙動が特殊）
- バックグラウンド復帰時に `visibilitychange` でタイマーが正しく再同期するか

3つ目は既存コードの `visibilitychange` ハンドラが該当し、実機でしか正しく検証できません。

---

## 自動化していないこと

**X（Twitter）側の操作、つまりいいね・リポスト・懸賞への自動応募は、この一式には含めていません。**

Gift Post Pacer 自身が「安全のための注意」でこう明記している通りです。

> いいね・リポストは必ずご自身の指で。自動化はXルール違反です。

X の自動化ルールおよびプラットフォーム操作ポリシーに反し、アカウント凍結の対象になります。このアプリの設計自体（75秒間隔・1時間48件の上限・ペース警告）が「人間が自分の手で、無理のないペースでやる」ことを支える作りになっており、そこにボットを繋ぐと設計意図と正面から矛盾します。

ここでの Qalti の使い道は、**あなた自身が作ったアプリの品質を実機で検証すること**です。それが Qalti が想定している用途でもあります。
