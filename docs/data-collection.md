# 3. データ収集手順書（SO-101）

キャリブレーション済みのleaderでfollowerを操作し、カメラ画像・関節状態・操作指令をLeRobotデータセットとして保存します。[セットアップ](setup.md)と[キャリブレーション](calibration.md)が完了していることを前提にします。

コマンドはすべてリポジトリルートで実行します。例はLeRobot 0.7.1に合わせたものです。実機での録画は未検証です。元になる公式資料は[Imitation Learning](https://huggingface.co/docs/lerobot/main/il_robots)と[カメラガイド](https://huggingface.co/docs/lerobot/main/cameras)です。

## 1. 環境と収集条件を準備する

アームとカメラを固定し、タスクの開始位置・終了条件を決めます。例では「赤いブロックをつかみ、箱へ入れる」を収集します。成功例を同じ手順で集め、慣れたら物体の初期位置などを変えてください。タスク内容・カメラ位置・画像サイズは、同じデータセット内で揃えます。

Linux / macOS:

```bash
source .venv-lerobot/bin/activate
FOLLOWER_PORT=/dev/ttyACM0
LEADER_PORT=/dev/ttyACM1
FOLLOWER_ID=so101_follower
LEADER_ID=so101_leader
DATASET_REPO_ID=local/so101_pick_place_test
DATASET_ROOT=./data/so101_pick_place_test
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
$DatasetRepoId = 'local/so101_pick_place_test'
$DatasetRoot = './data/so101_pick_place_test'
$Task = 'Pick up the red block and place it in the box.'
```

ポートは自分の実機の値に変更してください。macOSは`/dev/tty.usbmodem...`などを使います。`id`はキャリブレーション時と同じ値にします。各変数は現在のシェル内だけで有効です。新しいシェルを開いたら再設定してください。

この手順では`--dataset.push_to_hub=false`を指定するため、Hugging Faceのアカウントやログインは不要です。`local/...`はローカル収集用の識別子です。Hubへアップロードするときは、自分が書き込める`ユーザー名/データセット名`に変更します。

## 2. カメラ番号と映像を確認する

仮想環境を有効化した状態で、どのOSでも実行できます。

```text
lerobot-find-cameras opencv --output-dir outputs/captured_images
```

検出結果と`outputs/captured_images/`に保存された画像を確認し、目的のカメラの番号を控えます。以下はカメラ1台を`front`という名前で使う例です。`0`は実際の番号に変更してください。

Linux / macOS:

```bash
CAMERAS='{front: {type: opencv, index_or_path: 0, width: 640, height: 480, fps: 30}}'
```

Windows（PowerShell）:

```powershell
$Cameras = '{front: {type: opencv, index_or_path: 0, width: 640, height: 480, fps: 30}}'
```

複数カメラを使う場合は、辞書に`wrist`や`top`などの別名で項目を追加します。名前はデータセットの画像特徴名に使われるため、途中で変更しないでください。会議アプリなど、カメラを使う他のアプリは終了します。macOS / WindowsではターミナルやPythonにカメラアクセスを許可してください。

## 3. 映像を表示しながら操作を確認する

Linux / macOS:

```bash
lerobot-teleoperate \
  --robot.type=so101_follower \
  --robot.port="$FOLLOWER_PORT" \
  --robot.id="$FOLLOWER_ID" \
  --robot.cameras="$CAMERAS" \
  --teleop.type=so101_leader \
  --teleop.port="$LEADER_PORT" \
  --teleop.id="$LEADER_ID" \
  --display_data=true
```

Windows（PowerShell）:

```powershell
$teleopArgs = @(
  '--robot.type=so101_follower'
  "--robot.port=$FollowerPort"
  "--robot.id=$FollowerId"
  "--robot.cameras=$Cameras"
  '--teleop.type=so101_leader'
  "--teleop.port=$LeaderPort"
  "--teleop.id=$LeaderId"
  '--display_data=true'
)
lerobot-teleoperate @teleopArgs
```

Rerunの映像で、グリッパー・対象物・移動先が見え、操作中も映像が止まらないことを確認します。確認後は`Ctrl+C`で終了してから録画に進みます。表示できない環境では`--display_data=false`で動作させられますが、保存画像を確認してから収集してください。

## 4. 2エピソードだけローカル収集する

最初は短いテストとして、1エピソード30秒・リセット15秒・合計2エピソードを録画します。開始するとfollowerが動き、録画が進みます。リセット中もleaderによる操作が有効です。手を入れる前にアームを安全な位置に移してください。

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
  --display_data=true \
  --play_sounds=false \
  --dataset.repo_id="$DATASET_REPO_ID" \
  --dataset.root="$DATASET_ROOT" \
  --dataset.single_task="$TASK" \
  --dataset.fps=30 \
  --dataset.episode_time_s=30 \
  --dataset.reset_time_s=15 \
  --dataset.num_episodes=2 \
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
  '--display_data=true'
  '--play_sounds=false'
  "--dataset.repo_id=$DatasetRepoId"
  "--dataset.root=$DatasetRoot"
  "--dataset.single_task=$Task"
  '--dataset.fps=30'
  '--dataset.episode_time_s=30'
  '--dataset.reset_time_s=15'
  '--dataset.num_episodes=2'
  '--dataset.no_stamp=true'
  '--dataset.push_to_hub=false'
)
lerobot-record @recordArgs
```

`--dataset.no_stamp=true`は、現行バージョンが通常付加する日時サフィックスを無効にします。手順中の名前と、再開・可視化で使う名前を一致させるために指定しています。保存先がすでにある場合は、同じ新規録画コマンドを繰り返さず、別の名前・保存先にするか、後述の再開を使ってください。

### 録画中の操作

| キー | 動作 |
| --- | --- |
| `→` | 現在の録画区間、またはリセット待ちを早く終了する |
| `←` | 現在のエピソードを破棄して撮り直す。リセット中は直前の録画対象に適用される |
| `Esc` | 収集の終了を要求し、保存・終了処理に進む |

`Esc`は現在のエピソードを破棄する操作ではありません。失敗したデモを保存したくないときは`←`を使います。キー入力はOSや表示環境により、グローバル入力またはターミナル入力になります。ターミナルにフォーカスを置き、ログに操作が反映されるか確認してください。終了後も動画の書き込みが完了してプロンプトが戻るまで待ちます。

## 5. 保存されたデータを確認する

この例の保存先は`data/so101_pick_place_test/`です。`meta/info.json`、`data/`以下のParquet、`videos/`以下の動画などが生成されます。ファイル名や分割単位はLeRobotのバージョンによって異なります。

Linux / macOS:

```bash
lerobot-dataset-viz --repo-id "$DATASET_REPO_ID" --root "$DATASET_ROOT" --episode-index 0
```

Windows（PowerShell）:

```powershell
lerobot-dataset-viz --repo-id $DatasetRepoId --root $DatasetRoot --episode-index 0
```

映像が正しいカメラか、タスクが完了しているか、関節状態・操作指令に不自然な欠落がないかを確認します。エピソード番号は0始まりです。次のエピソードは`--episode-index 1`で確認します。

## 6. 本収集と再開

短いテストが正常なら、目的のタスク名・保存先・必要な長さ・エピソード数を決めて本収集します。例として`local/so101_pick_place_train`と`./data/so101_pick_place_train`を使えば、テストを分けて保存できます。まず少数を見直し、品質が揃ってから収集数を増やしてください。

同じデータセットに追加する場合は、手順4のコマンドに`--resume=true`を追加します。`repo_id`・`root`・アームID・カメラ名・解像度・FPSは既存データに合わせます。`--dataset.num_episodes`は、この実行で**追加する数**です。既存2本に2本追加すれば合計4本になります。

PowerShellでは、手順4の配列を再利用できます。

```powershell
lerobot-record @recordArgs --resume=true
```

## 7. 必要な場合だけHubへアップロードする

ローカル保存のみなら、この手順は不要です。アップロードする収集では、最初に書き込み権限のあるHugging Faceアカウントでログインします。トークンはコマンドに直書きせず、対話入力します。

```text
hf auth login
hf auth whoami
```

新規収集の`repo_id`を`自分のユーザー名/so101_pick_place_train`などに変更し、手順4の`--dataset.push_to_hub=false`を`--dataset.push_to_hub=true`に置き換えます。非公開で作成する場合は`--dataset.private=true`も追加してください。終了時にデータがHubへ送信されます。

すでに収集したローカルデータをアップロードする場合は、ログイン後、仮想環境で`python`を起動して次のコードを実行します。`YOUR_HF_USERNAME`を自分のユーザー名に置き換え、`root`に収集が正常終了したフォルダを指定してください。このコードを実行すると、そのデータをHubへアップロードします。

```python
from lerobot.datasets.lerobot_dataset import LeRobotDataset

dataset = LeRobotDataset(
    repo_id="YOUR_HF_USERNAME/so101_pick_place_test",
    root="./data/so101_pick_place_test",
)
dataset.push_to_hub(private=True)
```

`repo_id`はアップロード先、`root`は既存のローカル保存先です。ここでの`local/...`をHubの名前として使用しないでください。新しい非公開リポジトリを作成する例です。送信後はHubで内容と公開範囲を確認します。APIの詳細は[公式データセットガイド](https://huggingface.co/docs/lerobot/main/lerobot-dataset-v3)を参照してください。

## トラブル時

- **ポートが開けない**: ケーブル・電源・ポート番号・権限を確認し、他のテレオペレーションやシリアルモニターを終了します。
- **録画のたびにキャリブレーションが始まる**: 使用中の環境と、`robot.id` / `teleop.id`がキャリブレーション時と一致しているか確認します。
- **カメラが開けない / 解像度が合わない**: カメラ番号・OSのアクセス許可・他アプリの占有を確認し、実機が対応する解像度とFPSを指定します。
- **処理が30 FPSに届かない**: カメラ数や解像度を下げ、保存先ディスクとUSB帯域を確認します。FPSを下げる場合はカメラ側と`dataset.fps`を揃え、別のデータセットで収集してください。
- **キーボード操作が効かない**: ターミナルのフォーカスと入力バックエンドのログを確認します。macOSでは必要に応じてアクセシビリティ・入力監視を許可します。TTYのない実行環境ではキー操作できない場合があります。
- **動画の保存に失敗する**: 空き容量とエンコーダーを確認します。既定のAV1エンコーダーが使えない場合は、対応する環境で`--dataset.rgb_encoder.vcodec=h264`を指定して短い録画から確認してください。

## 完了条件

- 正しい保存先に、予定したエピソード数が保存されている。
- 可視化で、カメラ映像と操作データを確認できる。
- タスク説明・収集条件・使用した実機IDを控えている。
- Hubへ送信した場合は、リポジトリと公開範囲を確認している。
