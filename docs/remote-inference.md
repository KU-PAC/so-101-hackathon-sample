# 6. SSHポートフォワーディングによるリモート推論（ACT / SO-101）

ロボット側PCでカメラとモーターを制御し、GPUサーバーでACTの推論を実行します。[リモート環境構築](remote-setup.md)と[ACT学習](remote-act-training.md)で使ったSSH接続・学習済みモデルを利用します。ロボット側PCのコマンドはLinux / macOSのBash / ZshとWindowsのPowerShellを併記します。GPUサーバーはLinuxを前提にし、SSH接続後はロボット側PCのOSにかかわらずBashで実行します。macOS / Windowsでの実機推論は未検証です。

Windowsでは`ssh`・`scp`が使えるOpenSSHクライアントと、接続に必要な`cloudflared`・SSH設定を準備してください。変数は現在のシェル内だけで有効なので、新しいターミナルでは再設定します。

LeRobotのZenoh TCP通信を既存のSSH接続内で転送する構成です。推論用のCloudflare公開エンドポイントや、外部向けの7447番ポートは追加しません。2026年11月29日の実機ログで、15秒間のリモート推論と正常終了を確認しました。長時間の安定性・通信断時の動作・タスク成功率は未確認です。[LeRobot公式リモート推論](https://huggingface.co/docs/lerobot/main/remote_inference)と[OpenSSHのTCP転送](https://man.openbsd.org/ssh.1#L)をもとにしています。

## 1. 接続構成と前提

```mermaid
flowchart LR
    robot["ロボット側PC<br/>lerobot-rollout"] -->|Zenoh TCP| local["同PCのSSH待受<br/>127.0.0.1:7447"]
    local --> ssh["既存SSH接続<br/>Cloudflare Tunnel"]
    ssh --> server["GPUサーバー<br/>lerobot-policy-server<br/>127.0.0.1:7447"]
```

SSHの接続先は`<SSH_ALIAS>`というプレースホルダーで示します。[既存のSSH設定](remote-setup.md#1-ssh接続を確認するローカル)に合わせて置き換えてください。`cloudflared access ssh`の設定はそのまま使います。[Cloudflare公式のSSH接続手順](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/use-cases/ssh/ssh-cloudflared-authentication/)も参照できます。

SSHサーバーがローカルTCPフォワーディングと転送先`127.0.0.1:7447`への接続を許可していることが必要です。制限されている場合は、管理者に`AllowTcpForwarding`、`DisableForwarding`、`PermitOpen`の適用設定を確認してください。[OpenSSHサーバー設定](https://man.openbsd.org/sshd_config#AllowTcpForwarding)を参照してください。

この例は、収集時と同じSO-101 follower、6関節、`use_degrees=true`、frontカメラ640×480、30 FPS用です。カメラの位置・名前・解像度・キャリブレーションは学習時に合わせます。ACTは`temporal_ensemble_coeff=null`のモデルを使います。前の手順の標準ACT学習はこの設定です。30秒・1本・1,000ステップのモデルは処理確認用であり、実機のタスク成功は確認されていません。

## 2. 両PCにリモート推論の依存関係を追加する

ロボット側PCはこのリポジトリのルート、GPUサーバーは`~/so101-training`で、学習や録画を終了してから次をそれぞれ実行します。前の手順で作った`.venv-lerobot`を指定して、リモート推論用の依存関係を追加します。

Linux / macOSのロボット側PC・LinuxのGPUサーバー:

```bash
UV_BIN="$(command -v uv || printf '%s' "$PWD/.tools/uv/uv")"
"$UV_BIN" --no-config pip install \
  --python "$PWD/.venv-lerobot/bin/python" \
  -e "./lerobot[remote]"
.venv-lerobot/bin/python -c 'import zenoh, msgpack; print("[OK] Zenoh / MessagePack imports")'
source .venv-lerobot/bin/activate
```

Windowsのロボット側PC（PowerShell）:

```powershell
$UvCommand = Get-Command uv -ErrorAction SilentlyContinue
$UvBin = Join-Path $PWD '.tools\uv\uv.exe'
if ($UvCommand) { $UvBin = $UvCommand.Source }
$remoteInstallArgs = @(
  '--no-config'
  'pip'
  'install'
  '--python'
  '.\.venv-lerobot\Scripts\python.exe'
  '-e'
  './lerobot[remote]'
)
& $UvBin @remoteInstallArgs
.\.venv-lerobot\Scripts\python.exe -c "import zenoh, msgpack; print('[OK] Zenoh / MessagePack imports')"
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv-lerobot\Scripts\Activate.ps1
```

`remote`にはZenohとMessagePackが含まれます。`[OK] Zenoh / MessagePack imports`を確認してから次へ進みます。通常の録画用・学習用セットアップだけでは、この2つは導入されません。ローカルとリモートのLeRobotソースは、[環境構築手順](remote-setup.md#3-セットアップファイルを転送するローカル)と同じ版を使ってください。

以降はuvで作った`.venv-lerobot`を有効化し、インストール済みのCLIを直接実行します。

## 3. 推論サーバーの設定を転送する（ロボット側PC）

リポジトリルートで実行します。

Linux / macOS:

```bash
REMOTE_HOST='<SSH_ALIAS>'
ssh "$REMOTE_HOST" 'mkdir -p "$HOME/so101-training/configs"'
scp configs/remote-act-server.yaml "${REMOTE_HOST}:so101-training/configs/"
```

Windows（PowerShell）:

```powershell
$RemoteHost = '<SSH_ALIAS>'
ssh $RemoteHost 'mkdir -p ~/so101-training/configs'
scp configs/remote-act-server.yaml "${RemoteHost}:so101-training/configs/"
```

[configs/remote-act-server.yaml](../configs/remote-act-server.yaml)に、モデルの保存先、待受、関節・カメラの仕様をまとめています。モデルの保存先は起動コマンドで実際のパスに置き換えます。

YAMLの`robot_type: so_follower`は、今回収集したデータの`meta/info.json`に合わせています。ロボットを選ぶCLIの`--robot.type`には`so101_follower`を指定します。

`deployment: act-so101`と`semantics: so101-degrees-gripper-percent-v1`はクライアント側も同じ値にします。`semantics`は関節の順序と単位の取り決めです。名前だけ一致させても、異なる単位・関節順・カメラ構成のモデルは使えません。

## 4. 推論サーバーを起動する（GPUサーバー）

ロボット側PCのターミナルAから接続します。

Linux / macOS:

```bash
ssh "$REMOTE_HOST"
```

Windows（PowerShell）:

```powershell
ssh $RemoteHost
```

GPUサーバーで、学習とは別の`tmux`セッションを起動します。

```bash
tmux new -s act-policy
```

その中で実行します。`<RUN_NAME>`は学習結果の`act_YYYYMMDD_HHMMSS`に置き換えてください。

```bash
cd ~/so101-training
source .venv-lerobot/bin/activate
RUN_NAME='<RUN_NAME>'

lerobot-policy-server \
  --config_path=configs/remote-act-server.yaml \
  --model.repo_or_path="$PWD/outputs/train/$RUN_NAME/checkpoints/last/pretrained_model"
```

YAMLの`model.device: cuda`でGPUを使い、`zenoh.listen_endpoints`で`127.0.0.1:7447`だけを待ち受けます。CPUで検証する場合だけ`model.device`を`cpu`に変更してください。

モデル読み込みとウォームアップ後に、`Policy server ready: deployment=act-so101 ... awaiting one client`が表示されるまで待ちます。1つのサーバープロセスで同時に操作するロボットは1台です。学習済みモデルはGPUサーバーに置いたままで構いません。

## 5. SSHローカルポートフォワーディングを開始する（ロボット側PC）

別のターミナルBで実行し、このSSH接続を維持します。

Linux / macOS:

```bash
REMOTE_HOST='<SSH_ALIAS>'
ssh -N \
  -L 127.0.0.1:7447:127.0.0.1:7447 \
  -o ExitOnForwardFailure=yes \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  "$REMOTE_HOST"
```

Windows（PowerShell）:

```powershell
$RemoteHost = '<SSH_ALIAS>'
$sshArgs = @(
  '-N'
  '-L'
  '127.0.0.1:7447:127.0.0.1:7447'
  '-o'
  'ExitOnForwardFailure=yes'
  '-o'
  'ServerAliveInterval=15'
  '-o'
  'ServerAliveCountMax=3'
  $RemoteHost
)
ssh @sshArgs
```

ロボット側PCの`127.0.0.1:7447`が、SSH接続先から見た`127.0.0.1:7447`へ転送されます。認証後、プロンプトが戻らず待機するのが通常です。

`ExitOnForwardFailure`は転送の待受作成失敗を検出する設定で、推論サーバーの準備完了は保証しません。`ServerAlive...`もSSHの接続確認用であり、ロボットの停止期限ではありません。[OpenSSHの各設定](https://man.openbsd.org/ssh_config)を参照してください。

## 6. 15秒間のリモート推論を実行する（ロボット側PC）

ターミナルCで、リポジトリルートから実行します。前の録画・テレオペレーションは終了させてください。Linuxのポートは今回確認した`/dev/ttyACM0`、Windowsは`COM3`を例にしています。macOSは`/dev/tty.usbmodem...`などを使い、いずれも現在のfollowerのポートに変更してください。`lerobot-find-port`でUSBを抜いた場合は、USBを戻してから実行します。`id`はキャリブレーション時と同じ値にします。

Linux / macOS:

```bash
source .venv-lerobot/bin/activate
FOLLOWER_PORT=/dev/ttyACM0
FOLLOWER_ID=so101_follower
CAMERAS='{front: {type: opencv, index_or_path: 0, width: 640, height: 480, fps: 30}}'

lerobot-rollout \
  --robot.type=so101_follower \
  --robot.port="$FOLLOWER_PORT" \
  --robot.id="$FOLLOWER_ID" \
  --robot.use_degrees=true \
  --robot.cameras="$CAMERAS" \
  --inference.type=remote \
  --inference.endpoint=tcp/127.0.0.1:7447 \
  --inference.deployment=act-so101 \
  --inference.semantics=so101-degrees-gripper-percent-v1 \
  --fps=30 \
  --duration=15 \
  --display_data=false \
  --play_sounds=false \
  --return_to_initial_position=false
```

Windows（PowerShell）:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv-lerobot\Scripts\Activate.ps1
$FollowerPort = 'COM3'
$FollowerId = 'so101_follower'
$Cameras = '{front: {type: opencv, index_or_path: 0, width: 640, height: 480, fps: 30}}'

$rolloutArgs = @(
  '--robot.type=so101_follower'
  "--robot.port=$FollowerPort"
  "--robot.id=$FollowerId"
  '--robot.use_degrees=true'
  "--robot.cameras=$Cameras"
  '--inference.type=remote'
  '--inference.endpoint=tcp/127.0.0.1:7447'
  '--inference.deployment=act-so101'
  '--inference.semantics=so101-degrees-gripper-percent-v1'
  '--fps=30'
  '--duration=15'
  '--display_data=false'
  '--play_sounds=false'
  '--return_to_initial_position=false'
)
lerobot-rollout @rolloutArgs
```

接続が完了すると自動で動き始めます。タスクの開始姿勢と周囲の作業空間を整え、すぐに停止できる状態で実行してください。既定のbase戦略を使うため、このコマンドでは録画しません。クライアントに`--policy.path`やモデル用のデバイス指定を追加する必要はありません。

15秒はロールアウトの実行時間で、接続・終了処理の時間は別にかかります。途中で終了する場合はターミナルCで`Ctrl+C`を押します。この例は終了時の自動帰還を省くため`--return_to_initial_position=false`を指定しています。その後の切断時にはトルクが解除されるため、アームを支えられる状態にしてください。

## 7. 通信断と終了動作を確認する

最初は短時間で実行し、ローカルの制御ループとサーバーのログを確認します。通信が切れても、有効な受信済みアクションが残っている間は動作が続く場合があります。アクション不足時の目標位置保持はトルク解除ではなく、目標位置への追従も続くため、即時停止や完全な静止を意味しません。

通信断や期限超過を検出すると、ポリシーによる動作を終了して切断処理へ進みます。この手順は自動帰還を無効にしています。クライアントを強制終了した場合は通常の終了処理を保証できません。トルク解除後の姿勢を支えられる条件で、トンネル切断時の実際の動作も確認してください。

通信復旧後にロールアウトが自動で再開することは前提にしません。切断した実行を終了させ、サーバー・トンネルの状態を確認してからクライアントを起動し直します。

通常の終了は「ターミナルCのクライアント → BのSSH転送 → Aの推論サーバー」の順に`Ctrl+C`で行います。推論サーバーを`tmux`から切り離している場合は、GPUサーバーで`tmux attach -t act-policy`してから終了します。

## 8. 通信性能の評価とトラブル対応

確認済みの15秒の実行では、制御周期は29.89 Hz、受理した推論結果は6回、推論の往復時間は平均213 ms・最大263 msでした。処理時間超過とアクション不足による待機は0回で、終了時にはサーバーがセッション解放を確認しています。往復時間には画像処理・通信・サーバー処理などが含まれます。

実機で次を確認します。非同期推論でも、遅延した観測から生成されたアクションの鮮度は回復しません。

| 項目 | 確認する内容 |
| --- | --- |
| 遅延・ジッター | クライアントのturnaroundと、その変動・待機の発生頻度 |
| 帯域 | カメラ画像転送による回線負荷と、推論応答の遅延 |
| 長時間接続 | SSH・Cloudflare接続が継続し、切断を検知できるか |
| 終了動作 | クライアント停止・通信断後のアームの動作とトルク解除 |

初回は画像圧縮・ブレンド・タイムアウトの変更を加えず、標準値で確認してください。調整が必要になった場合は[公式のパラメーター説明](https://huggingface.co/docs/lerobot/main/remote_inference#parameters-that-matter)を参照します。

- **`zenoh`や`msgpack`がない**: 両PCで手順2を実行し、使用する`.venv-lerobot`を有効化したか確認します。
- **`Could not connect on port`の原因が`No such file or directory`**: 手順6で現在のUSBポートを再確認します。`Remote server deployment=...`まで表示されていれば、推論サーバーの検出は成功しています。followerのポート名・USB接続を確認し、`FOLLOWER_PORT`（PowerShellでは`$FollowerPort`）を更新して再実行してください。Linuxで`Permission denied`の場合は[シリアルポートの権限確認](calibration.md#linuxでシリアルポートの権限を確認する)に従います。Windowsでは、COM番号と、他のアプリが同じポートを使用していないかも確認します。
- **`Address already in use`**: 同じPCの7447番ポートに、前のSSH転送やサーバーが残っていないか確認します。Linuxでは`ss -ltnp 'sport = :7447'`、WindowsのPowerShellでは`Get-NetTCPConnection -LocalPort 7447 -State Listen`で調べられます。
- **`administratively prohibited`**: SSHサーバーのTCP転送制限を管理者に確認します。
- **`Connection refused`やサーバーが見つからない**: 推論サーバーのreadyログ、SSH転送の継続、両端の待受を確認します。GPUサーバーが待ち受けているのはSSH接続先のループバックです。
- **関節・カメラ・FPSの不一致**: YAML、クライアント、学習時の設定を比較します。`deployment`と`semantics`も両側で一致させてください。
- **待機や期限超過が多い**: 通信時間・画像転送・GPUの推論時間を確認します。タイムアウトを延ばすだけで対処せず、まず短時間の実測結果を確認してください。
