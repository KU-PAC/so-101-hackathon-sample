# 2. キャリブレーション手順書（SO-101）

leader（手で操作するアーム）とfollower（追従するアーム）の基準位置と可動範囲を登録します。[セットアップ手順](setup.md)でモーターID・通信速度の設定まで完了してから実施してください。

コマンドはすべてリポジトリルートで実行します。以降の例はLeRobot 0.7.1のCLI・実装に合わせています。Linux実機でキャリブレーションとテレオペレーションを確認済みです。macOS / Windowsでは未検証です。[公式SO-101ガイドとキャリブレーション動画](https://huggingface.co/docs/lerobot/main/so101#calibrate)も確認してください。

## 1. アームと環境を準備する

アームを作業台に固定し、各関節を手で動かせるスペースを確保します。キャリブレーションではトルクが解除されるので、アームを支えて落下を防いでください。関節を機械的な限界より先に押し込まないでください。

USBと、そのアームに対応する電源を接続します。テレオペレーションや録画のプロセスは終了させ、同じポートを同時に開かないようにします。

Linux / macOS:

```bash
source .venv-lerobot/bin/activate

# セットアップ時に確認したポートに変更
FOLLOWER_PORT=/dev/ttyACM0
LEADER_PORT=/dev/ttyACM1
FOLLOWER_ID=so101_follower
LEADER_ID=so101_leader
```

macOSは`/dev/tty.usbmodem...`など、実際に検出したポートを指定してください。

Windows（PowerShell）:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv-lerobot\Scripts\Activate.ps1

# セットアップ時に確認したCOM番号に変更
$FollowerPort = 'COM3'
$LeaderPort = 'COM4'
$FollowerId = 'so101_follower'
$LeaderId = 'so101_leader'
```

`id`はキャリブレーションファイルを識別する名前です。同じ実機では、今後のテレオペレーション・データ収集でもこの名前を使います。複数セットを持つ場合は、実機ごとに異なる名前を付けてください。USBポート名と`id`は別の設定です。

### Linuxでシリアルポートの権限を確認する

キャリブレーション前に、設定したポートの権限と現在のセッションの所属グループを確認します。

```bash
ls -l "$FOLLOWER_PORT" "$LEADER_PORT"
id -nG
```

たとえばポートが`root dialout`所有で`crw-rw----`となっている場合、現在のセッションに`dialout`グループが必要です。含まれていなければ、次を実行します。

```bash
sudo usermod -aG dialout "$USER"
```

現在のターミナルですぐに反映するには、次を実行します。

```bash
newgrp dialout
```

新しいシェルが開くため、仮想環境の有効化とポート・ID変数の設定をやり直してください。別の方法として、デスクトップからログアウトして再ログインするか、SSHなら切断して再接続します。ターミナルを開き直すだけでは、グループ変更が反映されない場合があります。

再ログイン後に`id -nG`で`dialout`が含まれることを確認し、仮想環境の有効化と本手順のポート・ID変数の設定をやり直してから、キャリブレーションを再実行します。デバイスの所有グループが異なる場合は、[セットアップの権限確認](setup.md#5-so-101の接続ポートを調べる)に従って実機の設定を確認してください。

`OSError: Permission denied`に続いて`Could not connect on port`と表示された場合は、この権限確認から対処します。`lerobot-find-port`はデバイス名の比較でポートを探すため、ポートを発見できても、実際に開く権限があるとは限りません。キャリブレーションコマンド自体は通常ユーザーで実行します。

## 2. followerをキャリブレーションする

Linux / macOS:

```bash
lerobot-calibrate \
  --robot.type=so101_follower \
  --robot.port="$FOLLOWER_PORT" \
  --robot.id="$FOLLOWER_ID"
```

Windows（PowerShell）:

```powershell
lerobot-calibrate --robot.type=so101_follower --robot.port=$FollowerPort --robot.id=$FollowerId
```

画面の指示に従って操作します。

1. 既存のキャリブレーションを再利用するか聞かれた場合、新しく測定するには`c`を入力してEnterを押します。Enterのみでは既存ファイルを再利用します。
2. 各関節を可動範囲の中央付近に移動します。基準姿勢は公式動画で確認し、姿勢を保ってEnterを押します。
3. 画面に表示された関節を順に、無理のない全可動範囲でゆっくり動かします。グリッパーも開閉します。現行実装では`wrist_roll`は全回転扱いで、範囲測定の対象から除外されています。画面に表示される関節リストを優先してください。
4. すべての対象関節を動かしたらEnterを押し、保存先の表示を確認します。

## 3. leaderをキャリブレーションする

Linux / macOS:

```bash
lerobot-calibrate \
  --teleop.type=so101_leader \
  --teleop.port="$LEADER_PORT" \
  --teleop.id="$LEADER_ID"
```

Windows（PowerShell）:

```powershell
lerobot-calibrate --teleop.type=so101_leader --teleop.port=$LeaderPort --teleop.id=$LeaderId
```

followerと同様に、基準姿勢の登録・関節の可動範囲測定・保存を行います。followerには`--robot.*`、leaderには`--teleop.*`を指定する点に注意してください。

## 4. 保存結果を確認する

両方の処理がエラーなく終了し、キャリブレーションJSONが保存されたことを確認します。標準の保存先は`~/.cache/huggingface/lerobot/calibration/`以下です。`HF_HOME`、`HF_LEROBOT_HOME`、`HF_LEROBOT_CALIBRATION`を設定している場合は保存先が変わるので、CLIに表示されたパスを確認してください。

Linux / macOS:

```bash
python -c 'from lerobot.utils.constants import HF_LEROBOT_CALIBRATION; print(HF_LEROBOT_CALIBRATION)'
```

Windows（PowerShell）:

```powershell
python -c "from lerobot.utils.constants import HF_LEROBOT_CALIBRATION; print(HF_LEROBOT_CALIBRATION)"
```

## 5. カメラなしで追従を確認する

両アームを近い姿勢に合わせ、まずleaderを小さく動かしてfollowerの追従方向を確認します。このコマンドを実行するとfollowerが動きます。周囲の物を避けてから実行してください。

Linux / macOS:

```bash
lerobot-teleoperate \
  --robot.type=so101_follower \
  --robot.port="$FOLLOWER_PORT" \
  --robot.id="$FOLLOWER_ID" \
  --teleop.type=so101_leader \
  --teleop.port="$LEADER_PORT" \
  --teleop.id="$LEADER_ID"
```

Windows（PowerShell）:

```powershell
$teleopArgs = @(
  '--robot.type=so101_follower'
  "--robot.port=$FollowerPort"
  "--robot.id=$FollowerId"
  '--teleop.type=so101_leader'
  "--teleop.port=$LeaderPort"
  "--teleop.id=$LeaderId"
)
lerobot-teleoperate @teleopArgs
```

終了は`Ctrl+C`です。終了時はトルクが解除されるため、アームを支えてください。姿勢が大きくずれる、関節が逆向きに動く、異音がする場合は停止し、ポート・ID・組み立て・測定範囲を確認します。再測定するときは手順2・3を実行し、既存ファイルの選択画面で`c`を指定します。

## 接続は成功するがfollowerが動かない場合

USB通信とモーターの駆動用電源を確認してください。接続に成功して制御ループが動いていても、実機に適合する電源が必要です。

今回の実機では、両アームに5 V / 4 AのACアダプターを使用した状態でfollowerが追従せず、followerに12 VのACアダプターを使用してテレオペレーションが動作しました。

SO-101には5 V電源を使う構成と12 V電源を使う構成があります。モーター本体の型番・定格電圧とキットの指定電源を確認し、適合するアダプターを各アームに接続してください。今回の12 Vでの動作結果は、すべてのSO-101に12 Vを推奨するものではありません。[メーカーの構成例](https://wiki.seeedstudio.com/robotics/soarm_physical_ai_course_chapter_2/#23-standard-edition-vs-pro-edition)も参照できます。

## 完了条件

- followerとleaderのキャリブレーションファイルがそれぞれ保存されている。
- 同じ`id`を指定したテレオペレーションで、関節とグリッパーが意図した方向に追従する。
- 使用したポートと`id`を控えている。

次は[データ収集手順](data-collection.md)に進んでください。
