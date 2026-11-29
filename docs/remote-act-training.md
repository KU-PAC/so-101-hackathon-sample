# 5. データ転送とリモートACT学習

[データ収集](data-collection.md)で保存したフォルダをSSH経由でLinuxサーバーへ転送し、ACTを学習します。[リモート環境構築](remote-setup.md)が完了していることを前提にします。

ローカル側はLinux / macOSのBash / ZshとWindowsのPowerShellを併記します。Windowsでは`ssh`・`scp`が使えるOpenSSHクライアントと、接続に必要な`cloudflared`・SSH設定を準備してください。SSH接続後のリモート側コマンドは、ローカルのOSにかかわらずLinuxサーバーのBashで実行します。変数は現在のシェル内だけで有効なので、新しいターミナルでは再設定してください。

基本コマンドはデータの場所・ACTの選択・実行ステップ数・保存先・Hub送信の無効化だけを指定します。バッチサイズやモデル構成は標準設定を使います。公式資料は[ACT](https://huggingface.co/docs/lerobot/main/act)と[実機データからの学習](https://huggingface.co/docs/lerobot/main/il_robots#train-a-policy)です。リモートでの学習実行は未検証です。

## 1. データセットを転送する（ローカル）

録画が正常終了し、プロンプトが戻ってから実行してください。次の名前は録画に成功した例です。別のデータを使う場合は、録画時の名前と保存先に合わせて変更します。コマンドはリポジトリルートで実行します。

Linux / macOS:

```bash
REMOTE_HOST='<SSH_ALIAS>'
DATASET_NAME=so101_check_20261129_055511
LOCAL_DATASET_ROOT="./lerobot/data/$DATASET_NAME"

ssh "$REMOTE_HOST" 'mkdir -p "$HOME/so101-training/data"'
scp -r "$LOCAL_DATASET_ROOT" "${REMOTE_HOST}:so101-training/data/"
```

Windows（PowerShell）:

```powershell
$RemoteHost = '<SSH_ALIAS>'
$DatasetName = 'so101_check_20261129_055511'
$LocalDatasetRoot = "./lerobot/data/$DatasetName"

ssh $RemoteHost 'mkdir -p ~/so101-training/data'
scp -r $LocalDatasetRoot "${RemoteHost}:so101-training/data/"
```

データセットのフォルダ全体を転送します。`meta/`、`data/`、`videos/`を分けたり、動画だけを転送したりしないでください。リモートの保存先は`~/so101-training/data/so101_check_20261129_055511/`になります。

データセットと学習結果はHubへ送信しません。Hugging Faceへのログインは不要です。ただし、ACTの標準設定は初回にResNet-18の事前学習済み重みをダウンロードするため、リモートからインターネットへの接続が必要です。

## 2. 学習用のセッションを開く（リモート）

ローカルから接続します。

Linux / macOS:

```bash
ssh "$REMOTE_HOST"
```

Windows（PowerShell）:

```powershell
ssh $RemoteHost
```

リモートで`tmux`を起動し、その中で環境と変数を設定します。

```bash
tmux new -s act
```

```bash
cd ~/so101-training
source .venv-lerobot/bin/activate
DATASET_NAME=so101_check_20261129_055511
DATASET_REPO_ID="local/$DATASET_NAME"
DATASET_ROOT="$PWD/data/$DATASET_NAME"
OUTPUT_DIR="$PWD/outputs/train/act_$(date +%Y%m%d_%H%M%S)"
```

`DATASET_REPO_ID`は録画時の識別子、`DATASET_ROOT`は転送先です。ここでの`local/...`はHub上のリポジトリを意味しません。転送したデータが別名なら、その録画時の識別子に合わせてください。

## 3. 転送したデータを読み込めるか確認する（リモート）

メタデータだけでなく、最初のカメラ画像も読み込んで確認します。

```bash
python - "$DATASET_REPO_ID" "$DATASET_ROOT" <<'PY'
import sys
from lerobot.datasets.lerobot_dataset import LeRobotDataset

dataset = LeRobotDataset(repo_id=sys.argv[1], root=sys.argv[2])
frame = dataset[0]
print(f"episodes: {dataset.num_episodes}, frames: {dataset.num_frames}")
print(f"front image: {tuple(frame['observation.images.front'].shape)}")
PY
```

確認済みのデータでは、`episodes: 1, frames: 898`と`front image: (3, 480, 640)`が想定値です。カメラ名を変えて収集した場合は、コード内の`front`も変更してください。

## 4. ACTを学習する（リモート）

最初は1,000ステップで、データ読み込み・学習・モデル保存まで確認します。`steps`は録画時間やエピソード数ではなく、学習の反復数です。

```bash
lerobot-train \
  --dataset.repo_id="$DATASET_REPO_ID" \
  --dataset.root="$DATASET_ROOT" \
  --policy.type=act \
  --policy.push_to_hub=false \
  --steps=1000 \
  --output_dir="$OUTPUT_DIR"
```

デバイスはLeRobotの標準の自動選択に任せ、利用可能なGPUがなければCPUを使用します。学習開始時のログで使用デバイスを確認してください。画面表示や外部の実験追跡サービスは起動しません。

この手順で使う30秒・1本のデータは学習処理の動作確認用です。本学習では成功デモを追加収集し、公式の目安である50エピソード程度から検討してください。学習ステップ数は`--steps=100000`などに変更できます。[公式の収集・学習手順](https://huggingface.co/docs/lerobot/main/il_robots)を参照してください。新しい学習を始めるときは日時付きの`OUTPUT_DIR`も設定し直します。

SSHを切る場合は、`Ctrl+B`を押して離してから`D`を押すと、学習を続けたまま`tmux`から抜けられます。再接続後に次を実行すると、同じ画面へ戻れます。

```bash
tmux attach -t act
```

## 5. 学習結果を確認して取得する

学習終了後、リモートの同じ`tmux`内で確認します。標準設定では最後のステップでもチェックポイントが保存されます。

```bash
echo "$OUTPUT_DIR"
ls "$OUTPUT_DIR/checkpoints/last/pretrained_model"
```

`pretrained_model/`にはモデル重みの`model.safetensors`、`config.json`、前処理・後処理の設定などが入ります。モデルを使うときは、このフォルダ全体を保持してください。`last`は最新チェックポイントを指します。

取得はローカルの別ターミナルから実行します。`<RUN_NAME>`は、上の`OUTPUT_DIR`の末尾にある`act_YYYYMMDD_HHMMSS`に置き換えてください。

Linux / macOS:

```bash
REMOTE_HOST='<SSH_ALIAS>'
RUN_NAME='<RUN_NAME>'
mkdir -p "./lerobot/outputs/remote/$RUN_NAME"
scp -r "${REMOTE_HOST}:so101-training/outputs/train/$RUN_NAME/checkpoints/last/pretrained_model" \
  "./lerobot/outputs/remote/$RUN_NAME/"
```

Windows（PowerShell）:

```powershell
$RemoteHost = '<SSH_ALIAS>'
$RunName = '<RUN_NAME>'
$LocalOutputDir = "./lerobot/outputs/remote/$RunName"
New-Item -ItemType Directory -Force -Path $LocalOutputDir | Out-Null
scp -r "${RemoteHost}:so101-training/outputs/train/$RunName/checkpoints/last/pretrained_model" "$LocalOutputDir/"
```

ローカルの`lerobot/outputs/remote/<RUN_NAME>/pretrained_model/`に保存されます。これでデータ転送・リモート学習・学習済みモデルの取得は完了です。

モデルをGPUサーバーに置いたままロボット側PCから利用する場合は、[リモート推論手順](remote-inference.md)に進んでください。この場合、モデルをロボット側PCへ取得する必要はありません。

## トラブル時

- **データ読み込み時にHubへアクセスしようとする**: `--dataset.root`が転送したフォルダを指し、その直下に`meta/info.json`があるか確認します。`data/データセット名/データセット名/`のように二重になっていないかも確認してください。
- **動画が読み込めない**: データセット全体が転送されたか確認し、`bash scripts/setup_training_linux.sh --check-only`で動画読み込みを再確認します。
- **`accelerate`や`trackio`がない**: `source .venv-lerobot/bin/activate`を確認し、`bash scripts/setup_training_linux.sh`を実行してください。録画用のセットアップだけでは学習用の依存関係が不足します。
- **CUDAのメモリー不足**: 必要な場合だけ学習コマンドに`--batch_size=4`を追加し、まだ不足する場合は`2`などへ下げます。
- **保存先がすでに存在する**: `OUTPUT_DIR`の日時を更新して新しい学習として開始します。
