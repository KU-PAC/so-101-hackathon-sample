# 3. データ収集手順書（SO-101）

キャリブレーション済みのleaderでfollowerを操作し、カメラ画像・関節状態・操作指令をLeRobotデータセットとして保存します。[セットアップ](setup.md)と[キャリブレーション](calibration.md)が完了していることを前提にします。

コマンドはすべてリポジトリルートで実行します。LeRobot 0.7.1を使い、Linuxの実機で30秒・1エピソードの録画、動画保存、正常終了を確認した設定を掲載しています。macOS / Windowsのコマンドは未検証です。元になる公式資料は[Imitation Learning](https://huggingface.co/docs/lerobot/main/il_robots)と[カメラガイド](https://huggingface.co/docs/lerobot/main/cameras)です。

## 1. 環境と収集条件を準備する

アームとカメラを固定し、タスクの開始位置・終了条件を決めます。例では「赤いブロックをつかみ、箱へ入れる」を収集します。成功例を同じ手順で集め、慣れたら物体の初期位置などを変えてください。タスク内容・カメラ位置・画像サイズは、同じデータセット内で揃えます。

Linux / macOS:

```bash
source .venv-lerobot/bin/activate
FOLLOWER_PORT=/dev/ttyACM1
LEADER_PORT=/dev/ttyACM2
FOLLOWER_ID=so101_follower
LEADER_ID=so101_leader
DATASET_REPO_ID="local/so101_check_$(date +%Y%m%d_%H%M%S)"
DATASET_ROOT="./lerobot/data/${DATASET_REPO_ID#local/}"
TASK='Pick up the red block and place it in the box.'
```

Windows（PowerShell）:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv-lerobot\Scripts\Activate.ps1
$FollowerPort = 'COM3'
$LeaderPort = 'COM4'
$FollowerId = 'so101_follower'
$LeaderId = 'so101_leader'
$DatasetRepoId = 'local/so101_check_' + (Get-Date -Format 'yyyyMMdd_HHmmss')
$DatasetRoot = './lerobot/data/' + ($DatasetRepoId -replace '^local/', '')
$Task = 'Pick up the red block and place it in the box.'
```

上のLinuxのポートは動作確認時の値です。USBを抜き差しすると番号が変わることがあるため、現在の実機の値に変更してください。macOSは`/dev/tty.usbmodem...`などを使います。`id`はキャリブレーション時と同じ値にします。各変数は現在のシェル内だけで有効です。新しいシェルを開いたら再設定してください。

データセット名に日時を付け、`lerobot/data/`以下に保存します。新しく録画するときは日時付きの変数も再設定してください。ローカル保存のみなので、Hugging Faceへのログインは不要です。

前の録画・テレオペレーションは終了させてください。`lerobot-record`自体がleaderの操作をfollowerへ送るため、`lerobot-teleoperate`を同時に起動する必要はありません。

## 2. カメラ番号と映像を確認する

仮想環境を有効化した状態で、どのOSでも実行できます。

```text
lerobot-find-cameras opencv --output-dir lerobot/outputs/captured_images
```

検出結果と`lerobot/outputs/captured_images/`に保存された画像を確認し、目的のカメラの番号を控えます。以下はカメラ1台を`front`という名前で使う例です。`0`は実際の番号に変更してください。

Linux / macOS:

```bash
CAMERAS='{front: {type: opencv, index_or_path: 0, width: 640, height: 480, fps: 30}}'
```

Windows（PowerShell）:

```powershell
$Cameras = '{front: {type: opencv, index_or_path: 0, width: 640, height: 480, fps: 30}}'
```

複数カメラを使う場合は、辞書に`wrist`や`top`などの別名で項目を追加します。名前はデータセットの画像特徴名に使われるため、途中で変更しないでください。会議アプリなど、カメラを使う他のアプリは終了します。macOS / WindowsではターミナルやPythonにカメラアクセスを許可してください。

## 3. 30秒・1エピソードをローカル収集する

成功した実行と同じく、30 FPSで30秒間、1エピソードだけ録画します。リセット待ちは入れず、画面表示・音声・Hubへの送信を無効にします。エンコーダーは標準設定のまま使います。画面表示を無効にしても、カメラ画像と関節データは保存されます。

Linux / macOS:

```bash
lerobot-record \
  --robot.type=so101_follower \
  --robot.port="$FOLLOWER_PORT" \
  --robot.id="$FOLLOWER_ID" \
  --robot.cameras="$CAMERAS" \
  --teleop.type=so101_leader \
  --teleop.port="$LEADER_PORT" \
  --teleop.id="$LEADER_ID" \
  --display_data=false \
  --play_sounds=false \
  --dataset.repo_id="$DATASET_REPO_ID" \
  --dataset.root="$DATASET_ROOT" \
  --dataset.single_task="$TASK" \
  --dataset.fps=30 \
  --dataset.episode_time_s=30 \
  --dataset.reset_time_s=0 \
  --dataset.num_episodes=1 \
  --dataset.no_stamp=true \
  --dataset.push_to_hub=false
```

Windows（PowerShell）:

```powershell
$recordArgs = @(
  '--robot.type=so101_follower'
  "--robot.port=$FollowerPort"
  "--robot.id=$FollowerId"
  "--robot.cameras=$Cameras"
  '--teleop.type=so101_leader'
  "--teleop.port=$LeaderPort"
  "--teleop.id=$LeaderId"
  '--display_data=false'
  '--play_sounds=false'
  "--dataset.repo_id=$DatasetRepoId"
  "--dataset.root=$DatasetRoot"
  "--dataset.single_task=$Task"
  '--dataset.fps=30'
  '--dataset.episode_time_s=30'
  '--dataset.reset_time_s=0'
  '--dataset.num_episodes=1'
  '--dataset.no_stamp=true'
  '--dataset.push_to_hub=false'
)
lerobot-record @recordArgs
```

`--dataset.no_stamp=true`は、現行バージョンが通常付加する日時サフィックスを無効にします。手順中の名前と、再開・可視化で使う名前を一致させるために指定しています。保存先がすでにある場合は、同じ新規録画コマンドを繰り返さず、別の名前・保存先にするか、後述の再開を使ってください。

`Recording episode 0`が表示されたら、leaderを操作してタスクを実行します。約30秒で録画が終わり、その後に動画保存と終了処理が続きます。プロンプトが戻るまで待ってください。終了時はトルクが解除されるため、アームを支えてください。

確認済みの実行では、30秒で898フレーム、約29.91 Hzを記録しました。接続開始から正常終了までは約45秒でした。保存時間はPCによって変わります。`Streaming encoding is disabled`は標準設定の案内であり、この手順では設定変更は不要です。

正常終了すると、カメラ・follower・leaderの`disconnected`と`Exiting`が表示されます。エラー後の後片付けでも`Exiting`は表示されるため、Tracebackがないことも確認してください。

## 4. 保存されたデータを確認する

保存先は手順1で設定した`DATASET_ROOT`（PowerShellでは`$DatasetRoot`）です。その中に`meta/info.json`、`data/`以下のParquet、`videos/`以下の動画などが生成されます。ファイル名や分割単位はLeRobotのバージョンによって異なります。

Linux / macOS:

```bash
lerobot-dataset-viz --repo-id "$DATASET_REPO_ID" --root "$DATASET_ROOT" --episode-index 0
```

Windows（PowerShell）:

```powershell
lerobot-dataset-viz --repo-id $DatasetRepoId --root $DatasetRoot --episode-index 0
```

映像が正しいカメラか、タスクが完了しているか、関節状態・操作指令に不自然な欠落がないかを確認します。エピソード番号は0始まりです。追加収集後の次のエピソードは`--episode-index 1`で確認します。

## 5. 収集数を増やす場合

最初の1本を確認してから、手順3の`--dataset.num_episodes=1`を必要な本数に変更します。エピソード間に物体を戻す時間が必要なら、`--dataset.reset_time_s=0`を`15`などに変更します。リセット中もleaderによる操作が有効です。

同じデータセットに追加する場合だけ、手順3のコマンドに`--resume=true`を追加します。日時付きの名前を作り直さず、既存の`repo_id`・`root`・アームID・カメラ設定・FPSを使ってください。`--dataset.num_episodes`は今回追加する数です。1本ある状態で1本追加すると合計2本になります。

PowerShellでは、手順3の配列を再利用できます。

```powershell
lerobot-record @recordArgs --resume=true
```

Hubへのアップロードが必要になった場合は、[公式データセットガイド](https://huggingface.co/docs/lerobot/main/lerobot-dataset-v3)を参照してください。

## トラブル時

- **`No such file or directory`で接続できない**: `lerobot-find-port`で対応を調べ、USBを戻した後に`.venv-lerobot/bin/python -m serial.tools.list_ports -v`で現在のポート名を再確認します。変わっていたら変数を設定し直してください。
- **`Device or resource busy`で接続できない**: 前の録画やテレオペレーションが残っている可能性があります。Linuxでは下のコマンドで使用中のPIDとCOMMANDを確認します。

  ```bash
  sudo fuser -v "$FOLLOWER_PORT" "$LEADER_PORT"
  ```

  前のLeRobotプロセスであることを確認して実行元のターミナルで終了します。終了しない場合は、`PID`を表示された数字に置き換えて`kill -TERM PID`、それでも残る場合だけ`kill -KILL PID`を使います。強制終了では未保存データが失われ、通常のトルク解除処理も実行されません。アームを支えて実行し、同じ`fuser`コマンドで解放を確認してから再試行してください。
- **`Sender has been blocked ... waiting for space in channel`が出る**: Rerunへの表示データ送信が詰まっています。この手順の`--display_data=false`で録画し、保存後に可視化してください。
- **保存先がすでにある**: 新規録画では手順1の日時付き変数を再設定します。中断した保存先はそのまま残し、新しい保存先で確認してください。
- **カメラが開けない**: カメラ番号を再確認し、カメラを使用する他のアプリを終了します。macOS / WindowsではターミナルやPythonのカメラアクセス許可も確認してください。

## 完了条件

- 30秒・1エピソードの録画と保存が終わり、Tracebackなしでプロンプトが戻る。
- 保存先に`meta/info.json`、Parquet、動画が生成されている。
- 保存したカメラ映像と操作データを確認できる。

収集したデータでACTを学習する場合は、[リモート環境構築](remote-setup.md)、[データ転送とリモートACT学習](remote-act-training.md)の順に進んでください。
