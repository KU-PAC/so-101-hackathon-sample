# 4. リモート学習環境の構築（Linux）

SSHで接続できるLinuxサーバーに、ACT学習用のLeRobot環境を作ります。既存のLinuxセットアップを再利用し、学習に必要な依存関係を追加する`scripts/setup_training_linux.sh`を実行します。実機・カメラの接続は不要です。

ローカル側のコマンドは、このリポジトリのルートでBash / Zshから実行します。`<SSH_ALIAS>`、`<REMOTE_HOSTNAME>`、`<REMOTE_USER>`は自分の接続設定に置き換えてください。この手順のリモート作業場所は`~/so101-training`です。

## 1. SSH接続を確認する（ローカル）

ローカルの`~/.ssh/config`に次のような設定があり、接続できていることを前提にします。すでに接続できていれば設定の追加は不要です。

```sshconfig
Host <SSH_ALIAS>
    HostName <REMOTE_HOSTNAME>
    User <REMOTE_USER>
    ProxyCommand cloudflared access ssh --hostname %h
    PubkeyAuthentication no
    PreferredAuthentications password,keyboard-interactive
```

以降の`ssh`と`scp`は同じエイリアスを使います。認証を求められたら通常どおり応答してください。

```bash
REMOTE_HOST='<SSH_ALIAS>'
ssh "$REMOTE_HOST"
```

## 2. OSパッケージを準備する（リモート）

Ubuntu / Debianの例です。他のディストリビューションでは、同等のパッケージをそのOSの方法で導入してください。管理者権限がない場合は管理者に依頼します。

```bash
sudo apt update
sudo apt install -y curl git ffmpeg build-essential pkg-config libevdev-dev tmux
exit
```

`tmux`は、SSHが切れても学習を続けるために使います。NVIDIA GPUを使う場合は、サーバーに対応するドライバーが導入されていることも確認してください。PyTorchはセットアップ時に`--torch-backend=auto`で選択します。

## 3. セットアップファイルを転送する（ローカル）

`setup_training_linux.sh`は、下の3ファイルも使用します。4ファイルを同じ`scripts/`に転送してください。

```bash
ssh "$REMOTE_HOST" 'mkdir -p "$HOME/so101-training/scripts"'
scp scripts/setup_training_linux.sh scripts/setup_linux.sh scripts/setup_unix.sh scripts/check_lerobot.py \
  "${REMOTE_HOST}:so101-training/scripts/"
```

データ収集時と同じLeRobotソースを使うため、ローカルの`lerobot/`のHEADも転送します。次はコミット済みのソースだけを転送するため、録画データや仮想環境は含みません。初回の環境構築で実行してください。

```bash
git -C lerobot archive HEAD | ssh "$REMOTE_HOST" \
  'mkdir -p "$HOME/so101-training/lerobot" && tar -x -C "$HOME/so101-training/lerobot"'
```

## 4. セットアップを実行する（リモート）

ローカルから接続します。

```bash
ssh "$REMOTE_HOST"
```

接続後、リモートで次を実行します。

```bash
cd ~/so101-training
bash scripts/setup_training_linux.sh
source .venv-lerobot/bin/activate
```

スクリプトはuv、Python 3.12、PyTorch、CPU版TorchCodec、LeRobotの`core_scripts,feetech,training`を導入します。ACTはLeRobot本体に含まれます。`training`を追加することで、`lerobot-train`が使うAccelerateなども導入します。[公式ACTガイド](https://huggingface.co/docs/lerobot/main/act)と[学習コマンドの依存関係](https://github.com/huggingface/lerobot/blob/712d75a8ae62b1ddb9219992ad10c118241eb13a/src/lerobot/scripts/lerobot_train.py)を参照してください。

CPU演算、利用可能なGPUでの演算、動画読み込み、ACTとAccelerateの読み込みを確認します。最後に次の2つが表示されれば環境構築は完了です。

```text
[OK] LeRobot smoke test passed (no hardware connected).
[OK] ACT / Accelerate imports; training device: cuda
```

利用可能なGPUがない場合、最後のデバイスは`cpu`になります。CPUでも動作確認できますが、学習には時間がかかります。GPUを使う予定なのに`cpu`だった場合は、学習開始前にドライバーとGPUの認識を確認してください。

新しいSSHセッションでは、`cd ~/so101-training`と`source .venv-lerobot/bin/activate`を再実行します。インストールせずに再確認する場合は、`bash scripts/setup_training_linux.sh --check-only`を使えます。

次は[データ転送とリモートACT学習](remote-act-training.md)に進んでください。リモートサーバー上でのセットアップ実行は、このリポジトリでは未検証です。
