# SO-101 ハッカソンサンプル

uvを使ったLeRobotの導入から、SO-101のキャリブレーション、データ収集、SSH経由のリモートACT学習・推論までの手順をまとめています。次の順に進めてください。

| 順番 | 手順書 | 内容 |
| --- | --- | --- |
| 1 | [セットアップ](docs/setup.md) | Linux / macOS / Windowsの環境準備、動作確認、USBポート確認、モーター初期設定 |
| 2 | [キャリブレーション](docs/calibration.md) | follower / leaderの基準位置・可動範囲の登録、追従確認 |
| 3 | [データ収集](docs/data-collection.md) | カメラ確認、30秒のローカル録画、保存データの確認、追加収集 |
| 4 | [リモート環境構築](docs/remote-setup.md) | SSH接続、Linux用スクリプトの転送、学習環境の準備 |
| 5 | [データ転送とACT学習](docs/remote-act-training.md) | データセット転送、リモート学習、学習済みモデルの取得 |
| 6 | [リモート推論](docs/remote-inference.md) | SSHポートフォワーディング、ACT推論サーバー、ロボット側クライアント |

対象はSO-101のleader / followerとUSBカメラです。コマンドはすべて、このREADMEがあるリポジトリルートで実行します。

セットアップ用スクリプトは次のとおりです。実行前に[OSごとの前提条件](docs/setup.md#1-前提条件)を確認してください。

```bash
# Linux
bash scripts/setup_linux.sh
source .venv-lerobot/bin/activate

# macOS（Apple Silicon）
bash scripts/setup_macos.sh
source .venv-lerobot/bin/activate
```

```powershell
# Windows（PowerShell）
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup_windows.ps1
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv-lerobot\Scripts\Activate.ps1
```

セットアップ完了後も、現在のターミナルでは上記の環境有効化が必要です。新しいターミナルを開いた場合も、環境を有効化してから`lerobot-find-port`などを実行してください。

専用環境は`.venv-lerobot/`に作成します。PyTorchは`uv pip install --torch-backend=auto`で導入し、対象GPUが検出されない場合はCPU版を選びます。詳細は[GPUの自動選択](docs/setup.md#gpuの自動選択とcpuへのフォールバック)を参照してください。

Linuxではソフトウェアのインストール・演算・動画読み込みに加え、実機のキャリブレーション・テレオペレーション・30秒1エピソードの録画と保存を確認済みです。Cloudflare経由のSSHポートフォワーディングを使ったACTのリモート推論も、15秒の実行と正常終了を確認しました。今回のfollowerは12 VのACアダプターで動作しました。実機ごとの電源仕様は[キャリブレーション手順](docs/calibration.md#接続は成功するがfollowerが動かない場合)を確認してください。macOS / Windows、リモート推論の長時間安定性・通信断時の動作・タスク成功率は未確認です。

公式資料: [LeRobotのインストール](https://huggingface.co/docs/lerobot/main/installation)、[SO-101](https://huggingface.co/docs/lerobot/main/so101)、[実機の模倣学習](https://huggingface.co/docs/lerobot/main/il_robots)。
