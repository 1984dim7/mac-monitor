<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="">
</p>

<h1 align="center">Monitor</h1>

<p align="center">
  Apple Silicon Mac のメニューバーに常駐する、日本語のシステムモニター。<br>
  温度・ファン・消費電力・SSD の SMART など、ふだん見えない情報を <b>sudo なし</b>で見られます。
</p>

<p align="center">
  <img src="docs/screenshot.png" width="360" alt="パネルのスクリーンショット">
</p>

## できること

| カード | 表示する内容 |
|---|---|
| ストレージ | 各ボリュームの空き容量と使用率（パネルの一番上に表示） |
| 温度 | SoC のダイ温度（最高 / 平均）、SSD、バッテリー、ファン回転数、全センサー一覧 |
| プロセス | CPU / メモリを多く使っているプロセス上位（システムのプロセスも含む） |
| CPU | 全体の推移と、高効率（E）/ 高性能（P）コアごとの使用率 |
| GPU | 使用率、GPU が使っているメモリ |
| メモリ | 使用量、メモリプレッシャー、圧縮、Wired、スワップ |
| 電力 | Mac 全体の消費電力、電源アダプタからの入力、バッテリーの充放電 |
| バッテリー | 最大容量（劣化度）、サイクル数、電圧 / 電流、残り時間、充電器のワット数 |
| ネットワーク・ディスク | 送受信速度、読み書き速度 |
| システム | ロードアベレージ、Wi-Fi の信号強度 / ノイズ / リンク速度、周辺機器のバッテリー |
| SSD の健康状態 | 寿命、総書き込み量、通電時間、不正シャットダウン回数、メディアエラー |

ほかにも:

- **2 つのデザイン**: すっきりした「モダン」と、ヘアライン加工のアルミ板にガラス管の温度計・本当に回る冷却ファン・アナログメーター・LED・液晶を並べた「クラシック」。パネル下のパレットボタンで切り替えられます
- メニューバーに出す項目を選べます（CPU、温度、メモリ、電力、ネットワーク、ファン）
- 高温が続いたとき、メモリ不足、熱による性能制限、SSD の警告を通知します。高温の通知には、CPU を一番使っているプロセスも書き添えます
- ログイン時の自動起動
- 各項目にカーソルを合わせると、その数値の意味を説明します

## 軽さ

パネルを閉じている間は、メニューバーの表示に必要な値しか読みません。

| 状態 | CPU | メモリ |
|---|---|---|
| パネルを閉じているとき | 約 0.2〜0.6% | 約 14〜40 MB |
| パネルを開いているとき（モダン） | 約 1〜2.5% | 約 40〜80 MB |
| パネルを開いているとき（クラシック、ファン回転中） | 約 2〜9% | 約 90〜130 MB |

（M5 MacBook Pro、更新間隔 2 秒で計測）

アプリ本体のサイズは約 2 MB です。外部とは一切通信しません。

## 動作環境

- Apple Silicon（M1 以降）の Mac
- macOS 14 Sonoma 以降

開発・動作確認は M5 / macOS 26 で行っています。Intel Mac には対応していません。

## インストール

1. [Releases](https://github.com/1984dim7/mac-monitor/releases) から `Monitor-x.y.z.zip` をダウンロードして展開します
2. `Monitor.app` を「アプリケーション」フォルダに移します
3. 開きます

このアプリは Apple の公証（notarization）を受けていないため、初回は「開けません」という警告が出ます。

- **システム設定 › プライバシーとセキュリティ** を開き、下の方にある「このまま開く」を押してください
- またはターミナルで次を実行してください

```bash
xattr -dr com.apple.quarantine /Applications/Monitor.app
```

## ソースからビルド

Xcode（または Command Line Tools）が入っていれば、次の手順でビルドできます。

```bash
git clone https://github.com/1984dim7/mac-monitor.git
cd mac-monitor
./scripts/build-app.sh --install   # ~/Applications にインストールして起動
```

| コマンド | 内容 |
|---|---|
| `./scripts/build-app.sh` | `build/Monitor.app` を作る |
| `./scripts/build-app.sh --install` | `~/Applications` にコピーして起動 |
| `./scripts/build-app.sh --zip` | 配布用の zip を作る |
| `Monitor.app/Contents/MacOS/Monitor --dump` | 取得した値をターミナルに表示 |
| `Monitor.app/Contents/MacOS/Monitor --bench` | 計測 1 回あたりの所要時間を表示 |

`v0.3.0` のようなタグを push すると、GitHub Actions がビルドして Release に zip を添付します。

## 仕組み（どこから値を読んでいるか）

| 値 | 読み取り元 |
|---|---|
| 温度 | IOHIDEventSystem の温度センサー（非公開 API） |
| ファン、消費電力 | AppleSMC（`F0Ac`、`PSTR`、`PDTR` などのキー） |
| SSD の SMART | IONVMeSMART ユーザークライアント（smartmontools と同じ仕組み） |
| CPU | `host_processor_info` |
| GPU | IORegistry の `IOAccelerator` › `PerformanceStatistics` |
| メモリ | `host_statistics64`、`vm.swapusage`、`kern.memorystatus_vm_pressure_level` |
| バッテリー | IORegistry の `AppleSmartBattery` |
| プロセス | `/bin/ps`（setuid root なので、sudo なしでシステムのプロセスも見えます） |
| Wi-Fi | CoreWLAN |

### 対応していないもの

CPU / GPU の周波数や、コアごとの消費電力は `powermetrics` からしか取れず、これには root 権限が要るため表示していません。

非公開 API を使っているので、App Store では配布できません。また、将来の macOS で一部の値が読めなくなる可能性があります。

## 類似ソフト

同じ方向性で、より多機能なソフトもあります。

- [Stats](https://github.com/exelban/stats) — オープンソースで無料のメニューバーモニター
- [iStat Menus](https://bjango.com/mac/istatmenus/) — 有料の定番
- [TG Pro](https://www.tunabellysoftware.com/tgpro/) — 温度とファンに特化
- [coconutBattery](https://www.coconut-flavour.com/coconutbattery/) — バッテリーの詳細
- [DriveDx](https://binaryfruit.com/drivedx) — ディスクの健康診断
- [asitop](https://github.com/tlkh/asitop) / [macmon](https://github.com/vladkens/macmon) — ターミナルで動く Apple Silicon 向けモニター

Monitor は「日本語で、各数値の意味まで分かること」と「軽さ」を重視しています。

## ライセンス

[MIT](LICENSE)
