# 1. セットアップ手順書（uv / SO-101）

LeRobot公式の[インストール手順](https://huggingface.co/docs/lerobot/main/installation)をもとに、Python 3.12の仮想環境をuvで作成し、LeRobotをインストールして動作確認します。SO-101用の`core_scripts,feetech`を含めています。

本手順はソフトウェアの導入と、SO-101の接続・モーター初期設定までを扱います。全コマンドは、このファイルの親ディレクトリにあるリポジトリルートで実行してください。

完了後は[キャリブレーション手順](calibration.md)に進みます。

## 1. 前提条件

インターネット接続とFFmpegが必要です。`lerobot/`がない場合は公式リポジトリをcloneするためGitも必要です。uvがなければ[公式インストーラー](https://docs.astral.sh/uv/getting-started/installation/)でこのフォルダの`.tools/uv/`に導入します。シェル設定ファイルは変更しません。

| OS | 対象 | FFmpegの準備 |
| --- | --- | --- |
| Linux | PyTorchのwheelがあるx86_64 / aarch64。WSL2もLinux版を使用 | Ubuntu / Debian: `sudo apt update && sudo apt install ffmpeg git build-essential pkg-config libevdev-dev` |
| macOS | Apple Silicon、macOS 14以降。MPS演算の確認は15以降 | Homebrew導入後に`brew install ffmpeg` |
| Windows | x64、Windows PowerShell 5.1以降またはPowerShell 7 | 下記のshared版FFmpegを準備 |

macOS Intelは現行LeRobotが要求するPyTorchの対象外のため、このセットアップでは対応しません。Apple SiliconでRosettaを利用している場合は、arm64のターミナルを使用してください。JetsonのCUDA対応は公式のJetson向け手順を参照してください。PyTorchは`--torch-backend=auto`で導入します。macOSは標準のPyTorchを使い、実行時にMPSまたはCPUを利用します。

Linuxの`evdev`など、一部のハードウェア依存関係はソースからビルドされるため、Cコンパイラーも必要です。

Windowsでは[FFmpeg公式ダウンロードページ](https://ffmpeg.org/download.html#build-windows)から案内される配布元で**shared版**を選び、展開した`bin`を`PATH`に追加してPowerShellを開き直してください。`ffmpeg.exe`だけでなく、`avcodec-*.dll`、`avformat-*.dll`、`avutil-*.dll`などが同じフォルダに必要です。静的リンク版の`ffmpeg.exe`だけではTorchCodecは動作しません。[TorchCodec公式のインストール要件](https://github.com/meta-pytorch/torchcodec#installing-torchcodec)を参照してください。

## 2. セットアップスクリプトを実行する

リポジトリルート（README.mdがあるフォルダ）で実行してください。スクリプト内のパスはスクリプトの配置場所を基準にするため、別の作業ディレクトリから絶対パスで実行することもできます。

Linux:

```bash
bash scripts/setup_linux.sh
```

macOS:

```bash
bash scripts/setup_macos.sh
```

Windows（PowerShell）:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup_windows.ps1
```

`ExecutionPolicy Bypass`は上記のプロセスだけに適用され、永続的な実行ポリシーは変更しません。

### セットアップ完了後、現在のターミナルで環境を有効化する

`bash scripts/setup_linux.sh`などのセットアップは子プロセスで実行されるため、終了しても現在のターミナルの仮想環境は切り替わりません。成功メッセージが表示されたら、続けて次を実行してください。新しいターミナルを開いたときも必要です。

Linux / macOS（Bash / Zsh共通）:

```bash
source .venv-lerobot/bin/activate
command -v lerobot-find-port
```

`command -v`の結果が、このリポジトリの`.venv-lerobot/bin/lerobot-find-port`になっていれば、以降のCLIを使用できます。プロンプトにすでに`(lerobot)`などが表示されていても、別の環境が有効な場合があります。

Windows（現在のPowerShellで実行）:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv-lerobot\Scripts\Activate.ps1
Get-Command lerobot-find-port
```

保存先を`LEROBOT_VENV_DIR`で変更した場合は、その環境の有効化スクリプトを使用します。

セットアップは次の順に処理します。

1. FFmpegの存在を確認し、uvとPython 3.12を準備する。
2. 既存の`lerobot/`を使用する。なければ`https://github.com/huggingface/lerobot.git`のmainをcloneする。
3. 専用の`.venv-lerobot/`を作成する。既存環境は再利用し、Python 3.12以外ならエラーで終了する。
4. `uv pip install --torch-backend=auto`でPyTorch / torchvisionを導入する。動画用TorchCodecはCPU版（macOSでは標準版）を導入し、`uv pip install -e ".../lerobot[core_scripts,feetech]"`で編集可能インストールする。
5. `uv pip check`で依存関係を検査し、共通の`scripts/check_lerobot.py`を実行する。

既存の`.venv/`と`lerobot/`のソース内容は変更しません。既存ソースの自動pullやブランチ切り替えも行いません。Python本体とパッケージのキャッシュにはuv標準の保存先を使います。Pythonの実行ファイルをグローバルな`bin`に追加せず、Windowsのレジストリにも登録しません。FFmpegなどのOSパッケージは事前に手動で導入してください。

参照時点のローカルソースはLeRobot 0.7.1です。システムのFFmpegを利用するため、公式要件に従いPyTorchとTorchCodecの互換性を確保する範囲（`torch>=2.11,<2.16`、`torchcodec>=0.12,<0.18`）を指定しています。全依存関係の固定は行っていないため、将来のmain更新に対する同一バージョンの再現は保証しません。

### GPUの自動選択とCPUへのフォールバック

[Astral公式の自動選択機能](https://docs.astral.sh/uv/guides/integration/pytorch/#automatic-backend-selection)に従い、uvがCUDAドライバーや対応するAMD / Intel GPUを検出し、適したPyTorchインデックスを選びます。対象GPUを検出できなければCPU用インデックスを使います。再実行時はPyTorch / torchvisionを再インストールするため、以前のCPU版が残って自動選択を妨げることを防ぎます。

`auto`はインストール先の自動選択であり、あらゆるGPUやモデルの動作保証ではありません。配布wheelの有無、GPU世代、LeRobotのバージョン制約によっては解決できない場合もあります。その場合のインストール失敗をCPUで自動再試行する機能は含めていません。導入後の演算確認で実際の利用可否を確認します。macOSは標準wheelにCPU / MPSの機能が含まれます。動画デコード用TorchCodecは学習のGPU設定とは独立してCPU版を使います。

## 3. 実機なしの動作確認

実機、カメラ、Hugging Faceログイン、モデルやデータセットのダウンロードは不要です。

- LeRobot、PyTorch、torchvision、OpenCV、Feetechドライバー、シリアル通信ライブラリの読み込み。
- CPUでの行列演算。利用可能なCUDA / MPSがあれば、そのデバイスでも演算を確認。
- FFmpegで一時的なテスト動画を生成し、LeRobotの動画読み込み関数でフレームの形状と色を確認。
- 公式の`lerobot-info`相当（`python -m lerobot.scripts.lerobot_info`）で環境情報を出力。

TorchCodec対応OSでは、TorchCodecの読み込み失敗をPyAVへの自動切り替えで隠さず、エラーとして扱います。最後に`[OK] LeRobot smoke test passed`が表示されれば成功です。実機の接続・キャリブレーション・学習の動作はこの確認には含みません。エラー時は終了コードが非ゼロになります。

## 4. 再確認と環境の利用

インストールを行わず、同じ環境を再確認できます。

```bash
# Linux（macOSではsetup_macos.sh）
bash scripts/setup_linux.sh --check-only

# 通常利用時
source .venv-lerobot/bin/activate
lerobot-info
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup_windows.ps1 -CheckOnly

# 通常利用時（Activate.ps1を許可する実行ポリシーの場合）
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv-lerobot\Scripts\Activate.ps1
lerobot-info

# 有効化なしでも実行可能
.\.venv-lerobot\Scripts\python.exe -m lerobot.scripts.lerobot_info
```

保存場所を変更する場合は環境変数を指定します。相対パスはリポジトリルートを基準に解決します。

```bash
LEROBOT_SOURCE_DIR=/path/to/lerobot LEROBOT_VENV_DIR=/path/to/venv bash scripts/setup_linux.sh
```

```powershell
$env:LEROBOT_SOURCE_DIR = 'C:\work\lerobot'
$env:LEROBOT_VENV_DIR = 'C:\work\lerobot-venv'
.\scripts\setup_windows.ps1
```

Unix版では`LEROBOT_EXTRAS`で追加依存関係を選択できます。通常は既定の`core_scripts,feetech`を使い、[リモート学習用スクリプト](remote-setup.md)では`core_scripts,feetech,training`を使います。

## 5. SO-101の接続ポートを調べる

組み立ては[公式SO-101ガイド](https://huggingface.co/docs/lerobot/main/so101)を参照してください。leaderは手で動かす入力側、followerは実際の作業を行う出力側です。各アームを固定し、実機に対応した電源を使用します。

手順2で`.venv-lerobot`を有効化したターミナルで、各コントローラーのUSBポートを1台ずつ確認します。

```text
lerobot-find-port
```

`command not found`になる場合は、現在のターミナルで`source .venv-lerobot/bin/activate`を実行してください。有効化せずにLinux / macOSで実行する場合は、`.venv-lerobot/bin/lerobot-find-port`とフルパスを指定することもできます。Windowsでは`.\.venv-lerobot\Scripts\lerobot-find-port.exe`を使います。

画面に指示されたら、調べたい側のUSBケーブルだけを抜いてEnterを押し、表示されたポートを控えてUSBを戻します。leaderとfollowerを取り違えないようにラベルを付けてください。

| OS | ポートの例 |
| --- | --- |
| Linux | `/dev/ttyACM0`、`/dev/ttyUSB0` |
| macOS | `/dev/tty.usbmodem...` |
| Windows | `COM3`、`COM4` |

番号は接続順によって変わるため、この例をそのまま使わず実際の値に置き換えます。Windowsでポートが出ない場合は、デバイスマネージャーでボードの認識とメーカー指定のUSBドライバーを確認してください。WSL2ではUSB機器をWSL側へ接続する設定も必要です。

Linuxで権限エラーが出る場合は、デバイスの所有グループを確認します。Ubuntu / Debianで`dialout`の場合は、次を実行してログアウト・再ログインします。

```bash
ls -l /dev/ttyACM0
id -nG
sudo usermod -aG dialout "$USER"
```

実際のデバイス名・グループに合わせてください。現在のターミナルですぐに反映する場合は`newgrp dialout`を実行します。新しいシェルが開くため、仮想環境を有効化し、使用するポート・ID変数を再設定してください。別の方法としてデスクトップからログアウト・再ログイン（SSHなら切断・再接続）します。`id -nG`で`dialout`を確認してから先へ進みます。ターミナルを開き直すだけでは反映されない場合があります。`lerobot-find-port`で名前を検出できても、そのポートを開く権限があるとは限りません。

## 6. モーターIDと通信速度を初期設定する（未設定の実機のみ）

新品のモーターや、別の実機から転用したモーターには、一意のIDと通信速度の設定が必要です。設定済みキットではメーカーの出荷状態を確認し、不要ならこの手順を省略します。これは次のキャリブレーションとは別の作業です。

設定は**コントローラーにモーターを1個だけ接続して**行います。全モーターがつながった状態では実行しません。配線を変えるときはモーター電源を切り、接続を確認してから給電し、プロンプトに応答してください。細かな接続順は[公式モーター設定動画](https://huggingface.co/docs/lerobot/main/so101#configure-the-motors)を参照します。

Linux / macOS（ポートは実機の値に変更）:

```bash
FOLLOWER_PORT=/dev/ttyACM0
LEADER_PORT=/dev/ttyACM1

# followerを設定し、完了してからleaderに進む
lerobot-setup-motors --robot.type=so101_follower --robot.port="$FOLLOWER_PORT"
lerobot-setup-motors --teleop.type=so101_leader --teleop.port="$LEADER_PORT"
```

Windows（PowerShell）:

```powershell
$FollowerPort = 'COM3'
$LeaderPort = 'COM4'

# followerを設定し、完了してからleaderに進む
lerobot-setup-motors --robot.type=so101_follower --robot.port=$FollowerPort
lerobot-setup-motors --teleop.type=so101_leader --teleop.port=$LeaderPort
```

画面で指定されたモーターだけを接続し、Enterで設定を進めます。現行の標準構成では次のIDを使います。

| 関節 | ID |
| --- | --- |
| shoulder_pan | 1 |
| shoulder_lift | 2 |
| elbow_flex | 3 |
| wrist_flex | 4 |
| wrist_roll | 5 |
| gripper | 6 |

両アームの設定が完了したら電源を切り、公式の組み立て図に従って各アーム内のモーターを数珠つなぎに接続します。leaderとfollowerはそれぞれのコントローラーにつなぎます。

## 7. エラー時

- **FFmpeg / TorchCodecが読み込めない**: `ffmpeg -version`と共有ライブラリの配置を確認してください。Windowsではshared版の`bin`を`PATH`に追加し、PowerShellを開き直します。TorchCodecとPyTorchの組み合わせは[公式互換表](https://github.com/meta-pytorch/torchcodec#compatibility-with-torch-versions)で確認できます。
- **Linuxで共有ライブラリが見つからない**: FFmpegの実行ファイルのみをコピーせず、ディストリビューションのパッケージで導入してください。
- **WSL2でキーボード操作を使用する**: 公式手順に従って`sudo apt install libevdev-dev`後、環境を有効化して`uv pip install evdev`を実行してください。実機USBのWSLへの接続設定は別途必要です。
- **依存関係が解決できない / wheelがない**: OS、CPUアーキテクチャ、ローカルソースのバージョンを確認してください。ソースの対応範囲が変わった場合は、バージョン範囲の見直しが必要です。

## 完了条件

- スモークテストの最後に`[OK] LeRobot smoke test passed`が表示される。
- leader / followerそれぞれのUSBポートを確認できている。
- モーターIDと通信速度が設定済みで、配線・固定が完了している。

ソフトウェアの導入確認はLinuxで実施済みです。macOS / Windowsおよび実機を使うモーター設定は未検証です。次は[キャリブレーション手順](calibration.md)に進んでください。
