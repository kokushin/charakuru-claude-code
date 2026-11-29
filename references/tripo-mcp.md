# Tripo Studio の操作経路（公式 MCP とブラウザ）

Tripo Studio には公式の MCP（`https://msapi.tripo3d.ai/mcp`、Studio アカウントに OAuth でサインイン）があります。これを使うと、画面を操作せずに生成・セグメンテーション・UV・再テクスチャ・リグ・書き出しができます。クレジットはブラウザで使うときと同じ Studio の残高から引かれます。

この Skill では、**MCP が使えれば MCP、まだ入っていなければ導入してよいかユーザーに聞き、断られたら従来どおりブラウザ（Claude in Chrome）で Tripo を操作**します。キットの Tripo 系 Skill（`tripo-agent-workflow`、`tripo-studio-download`）はブラウザ操作を前提に書かれていますが、**操作経路だけはこの文書に従い**、確認地点・設定値・取得物の検査・登録・クレジットの扱いはキットに従います。

ツールの引数や復旧の細部は、接続中のツール説明と入力スキーマが正です。Tripo 公式の Skill（`tripo-studio-mcp`）が入っていれば、それも合わせて読みます。

## 操作経路を決める

最初の Tripo 操作の前（通常は候補工程の begin の直後）に決めます。決めた経路は作業ログに「Tripo 経路: MCP」「Tripo 経路: ブラウザ（MCP の導入を辞退）」のように残し、同じ制作の以降の工程・セッションではログに従います。辞退された場合は同じ制作の中で聞き直しません（ユーザーから言われたら見直します）。MCP を選んだ制作でも、新しいセッションではツールが見えるかを毎回確かめます。

まず `claude mcp list` を実行し、URL が `https://msapi.tripo3d.ai/mcp` の行を探します。サーバーの名前は `tripo` とは限らないので、URL で見分けます。**導入されているかどうかは、このセッションのツールではなく `claude mcp list` の設定で判断します。** セッションの途中で MCP を外しても、そのセッションには接続済みのツールが残り、呼び出しも成功してしまうためです（2026年11月に確認）。

| `claude mcp list` の行 | このセッションのツール | 状態と次にやること |
| --- | --- | --- |
| ない | （残っていても使わない） | **未導入**。下の「導入してよいか聞く」。Tripo のツールが残っていれば、このセッションの途中で外された名残なので使わない |
| Connected | `tripo_list_model_assets` で終わる名前のツールがある（例 `mcp__tripo__tripo_list_model_assets`。遅延読み込みなら ToolSearch で `tripo` を検索して読み込む） | **使える**。読み取り専用の確認として、モデル資産を2件まで一覧する。呼び出しが成功すれば（空の一覧でもよい）MCP 経路 |
| Connected | ない | **接続済みだがツールが見えない**。このセッションが接続より前に始まっている。`/mcp` で再接続するか、Claude Code を再起動（`claude --continue` で会話を引き継げる）してもらう |
| Needs authentication | `authenticate` ツール（例 `mcp__tripo__authenticate`）があることもある | **未サインイン**。下の「ログイン手順を案内する」。サインインを断られたらブラウザ経路 |
| Failed | ― | **接続に失敗**。表示されたエラーを伝え、復旧を待つかブラウザ経路で進めるかを聞く |

作業の途中で Tripo のツールが認証エラーを返したときも、未サインインとして扱います。`claude` コマンドを実行できない環境では、このセッションのツールの有無で判断します。

### 導入してよいか聞く

AskUserQuestion で、「MCP を導入する（推奨）」「ブラウザ操作で進める」の2択で聞きます。質問には次を書きます。

- Claude Code のユーザー設定（全プロジェクト共通）に `tripo` という MCP サーバーを追加すること。外すときは `claude mcp remove tripo -s user`
- サインインはユーザーがブラウザで行うこと（OAuth。サインインの間だけ localhost の 3000 番ポートを使う）
- クレジットは Studio と同じ残高から引かれ、MCP にしても安くはならないこと

同意を得たら、Tripo 公式の手順のとおり追加します。

```sh
claude mcp add --transport http --scope user --client-id studio-claude-code --callback-port 3000 tripo https://msapi.tripo3d.ai/mcp
```

- `tripo` という名前が別の URL ですでに使われていたら、消したり上書きしたりせず、別の名前で追加してよいかユーザーに聞きます。
- 追加したら、下の「ログイン手順を案内する」に進みます。

断られたら、ブラウザ経路で進めます（[工程メモ](stages.md)と、キットの `tripo-agent-workflow`・`tripo-studio-download` のとおり）。

### ログイン手順を案内する

MCP が入っていてもサインインしていなければ、Tripo のツールは使えません。導入した直後、新しいセッションでサインインが切れていたとき（Needs authentication）、作業の途中でツールが認証エラーを返したときに、次の手順でサインインを案内します。

Claude はパスワードを尋ねたり入力したりしません。サインインはユーザーがブラウザで行い、Claude がやるのは認可 URL を渡すことと、ユーザーが貼ったコールバック URL を完了ツールに渡すことだけです。コールバック URL には一度きりのコードが入っているので、作業ログには書きません。

1. **サインイン用の URL を用意する**: このセッションに Tripo のサーバーの `authenticate` ツール（例 `mcp__tripo__authenticate`。遅延読み込みなら ToolSearch で `tripo authenticate` を検索）があれば呼び、返ってきた認可 URL を案内に入れます。ツールがなければ（MCP をこのセッションの途中で追加した場合など）、案内の 2・3 だけを示します。
2. **ユーザーに案内する**: 次の内容をユーザーに伝えます（`<名前>` はサーバーの名前、通常 `tripo`）。

   > Tripo Studio MCP にサインインしていません。次のどれかでサインインしてください。クレジットのある Tripo Studio のアカウントを使ってください。
   >
   > 1. 次の URL をブラウザで開き、Tripo Studio にサインインしてアクセスを許可する: `<authenticate が返した URL>`
   >    許可した後に「このサイトにアクセスできません」などと表示されたり、関係のないページが開いたりしたら、そのページのアドレスバーの URL（`http://localhost:3000/callback?code=…` で始まるもの）を丸ごとここに貼ってください。
   > 2. Claude Code で `/mcp` と入力し、一覧から `<名前>` を選んで、認証（Authenticate）を選ぶ。ブラウザが開いたら、1 と同じようにサインインして許可する。
   > 3. Claude Code で `! claude mcp login <名前>` と入力する。ブラウザが開かない環境（SSH など）では `! claude mcp login <名前> --no-browser` で URL を表示させる。
   >
   > 終わったら「サインインした」と返信してください。MCP を使わずにブラウザ操作で進める場合は、そう伝えてください。

3. **コールバック URL を貼られたら**: その URL を Tripo のサーバーの `complete_authentication` ツール（例 `mcp__tripo__complete_authentication`）の `callback_url` に渡します。この呼び出しをユーザーに断られたら繰り返さず、案内の 2 か 3 でサインインしてもらいます。
4. **サインインできたか確かめる**: Tripo のツール（`tripo_list_model_assets` で終わる名前）が見えるかを確かめ、モデル資産を2件まで一覧します。空の一覧でも、呼び出しが成功すればサインインできています。ただし MCP が見るのはサインインした個人アカウントだけで、別のアカウントやチームのワークスペースの資産は見えません。ブラウザで作ったモデルがあるはずなのに空なら、どのアカウントでサインインしたかをユーザーに確かめてもらいます。ツールが見えなければ、`/mcp` で再接続するか、Claude Code を再起動（`claude --continue` で会話を引き継げる）してもらいます。違うアカウントでサインインしたと言われたら、`! claude mcp logout <名前>` でサインアウトしてもらい、この手順をやり直します。

うまくいかないとき:

- **3000 番ポートが使われている**: サインインの戻り先（localhost の 3000 番ポート）を別のアプリ（開発用の Web サーバーなど）が使っていると、サインインが完了しないことがあります。案内の 1 で戻り先が開けなかったときや、別のアプリのページが開いたときは、アドレスバーの URL（`code=` を含むもの）を貼ってもらえば完了できます。それでもだめなら、どのアプリが使っているか（macOS は `lsof -nP -iTCP:3000 -sTCP:LISTEN`、Windows は `netstat -ano | findstr :3000`）を伝え、ユーザーに止めてもらってからやり直します。Claude はほかのアプリを勝手に止めません。
- **作業の途中でサインインが切れた**: その操作を止めてこの手順でサインインしてもらい、再開は「MCP で守ること」の復旧手順に従います（書き込みは元の `idempotency_key` で記録を探し、投げ直すかはユーザーが決める）。
- **サインインを断られた**: ブラウザ経路で進め、作業ログに「Tripo 経路: ブラウザ（MCP のサインインを辞退）」と残します。

### MCP にない操作

接続中のツールに当たる操作がない場合は、その操作だけブラウザで行い、ユーザーに一言伝えます（Chrome の接続とログイン済みタブが必要）。ツールはあっても Studio の機能と同じ処理か分からない場合は、ユーザーにそう伝え、MCP で試すかブラウザで行うかを決めてもらいます。どちらも使えなければ止めて報告します。別の操作（再メッシュなど）で勝手に代用しません。

## MCP で守ること

- **書き込み1回に `idempotency_key` 1つ**: 生成・インポート・セグメンテーション・UV・テクスチャ・リグ・書き出しは、それぞれ固有のキーで1回だけ投げます。キーは `charakuru-<REQUEST_ID>-<用途>`（例 `charakuru-<REQUEST_ID>-head-cand-1`）の形にし、作業ログにツール名・キー・返ってきた `task_id` を残します。
- **完了の確認は `tripo_get_model_task`（画像は `tripo_get_image_task`）を間隔をあけて読む**: 目安は 15〜30 秒おき、1件 15 分まで。超えたら `task_id` と最後の状態をログに残してユーザーに伝えます。進捗の割合（100% など）は完了の証拠にしません。成功したら、以降の操作には返ってきた新しい ID を使います。
- **応答が分からないまま終わっても投げ直さない**: タイムアウトや `task_id` のない応答は、`tripo_get_model_task_by_idempotency_key`（画像は `tripo_get_image_task_by_idempotency_key`）に元のツール名とキーを渡して元の記録を探します。見つからなくても、受け付けられていない・課金されていないとは言えません。状況をユーザーに伝え、投げ直すかどうかはユーザーが決めます。
- **エラーは `action` に従う**: `recover_task` のときだけ復旧ツールを使います。`wait_for_service` や `correct_input` などは、その操作を止めて報告します。認証エラー（サインイン切れ）は「ログイン手順を案内する」に進みます。
- **同時に動かせるタスク数**: プランごとに上限があります（Basic は1件）。4候補などは、前のタスクが終わってから次を投げます。まとめて並列に投げません。動いているタスクは `tripo_list_active_model_tasks` で確かめられます。
- **クレジット**: MCP には残高や見積もりを読むツールがありません。開始時残高と工程の区切りの残高は Studio の画面で確かめます（ユーザーに読んでもらうか、ログイン済みタブがあれば Claude が表示を読むだけにする）。各操作の消費は Tripo 公式の[クレジット規則](https://github.com/Tripo-Developer/Tripo-Studio-MCP/blob/main/skills/tripo-studio-mcp/references/credit-rules.md)の参考値で見積もり、作業ログに「見積」と書いて記録します。次の操作の見積を足すと合意した上限を超えるなら、投げる前に止めて相談します。工程の complete の前に実残高を確かめ、見積との差をログに残します。
- **署名付き URL とアップロード許可は秘密として扱う**: 作業ログ、ユーザーへの報告、キットの取得記録に URL を書きません（モデル ID とファイル名を残す）。期限が切れたら、同じ資産・書き出しを読み直して新しい URL をもらいます。

## ファイルを送る

ローカルの画像（参照画像）やモデル（キットが書き出した GLB・FBX）を MCP に渡す手順です。Codex で作った画像も、Tripo 上の画像 ID ではなくローカルファイルとしてこの手順で送ります。

1. ファイルの実サイズ（バイト）と種類を確かめます（PNG は `image/png`、モデルは `glb`・`fbx` など）。
2. 画像は `tripo_create_image_upload_grant`（`content_type`・`size_bytes`）、モデルは `tripo_create_model_upload_grant`（`format`・`size_bytes`）でアップロード許可をもらいます。画像は PNG・JPEG・WebP で 20 MiB まで、モデルは GLB・FBX・OBJ・STL で 100 MiB までです（ブラウザ版の Smart UV の 150 MB より小さい）。
3. `<skill>/scripts/tripo_mcp_transfer.sh put` で送ります。許可の `upload_url` と `required_headers` は、URL をコマンドの引数や出力に出さないよう、curl の設定形式で標準入力から渡します。モデルの Content-Type は `application/octet-stream` です。

   ```bash
   bash "<skill>/scripts/tripo_mcp_transfer.sh" put "<制作フォルダ>/work/parts/final/head/front.png" <<'EOF'
   url = "<upload_url>"
   header = "Content-Type: image/png"
   header = "<required_headers の残りを1行に1つ>"
   EOF
   ```

4. 成功したら、許可の `object_key` を次の入力に使います（画像は `image_key` や各方向の欄、モデルは `tripo_import_model` の `resource_key`）。モデルはインポートのタスク完了を待ち、返った `model_id` を以降の `source_model_id` にします。`tripo_import_model` の `skip_normalization`・`use_original_uv` は指定しません。既定では大きさと位置が正規化されますが、キットの組立（`assemble`）と骨の読み戻し（`import-bones.mjs`）がその変更を取り除く前提です。向きの補正（`transform_matrix`）は下の「アップロード時の向き」に従います。

## 受け取る

キットの `tripo-studio-download` の検査と取得記録はそのまま使い、「Studio で Export を押してブラウザに保存させる」部分だけを MCP の書き出しとダウンロードに置き換えます。

1. `tripo_export_model` で FBX を書き出します。`source_model_id` に書き出すモデル、`format: fbx`、`fbx_preset: blender`（ブラウザ版の Blender プリセットに当たる）、`texture_packaging: embedded`（FBX に埋め込み。FBX では指定が必須）にします。キットの登録は埋め込みテクスチャに対応していて、ZIP の展開も要りません。`texture_packaging: zip` にした場合は、従来どおり `<skill>/scripts/stage_tripo_zip.sh` で展開します。再テクスチャの返却は `texture_size: 4096` も指定します（キットの組立は 4096×4096 の Base Color が必要）。`export_orientation` は指定しません。
2. 書き出しタスクの完了を待ち、タスクの `export_id`（`task_id` ではない）を `tripo_get_model_export` に渡して `download_url` を得ます。
3. 受け取り用のフォルダ（例 `<制作フォルダ>/work/mcp-inbox`）を作っておき、キットの `receive.mjs prepare` を `--downloads` にそのフォルダ、`--model` に書き出し元の `model_id` を指定して実行し、`job` と `source` を控えます。
4. `source` のパスへダウンロードします（HTTP/2 の curl を使う。Tripo の検証では、Python で 403 になった新しいリンクが curl の HTTP/2 で取れた）。

   ```bash
   bash "<skill>/scripts/tripo_mcp_transfer.sh" get "<prepare が返した source>" <<'EOF'
   url = "<download_url>"
   EOF
   ```

5. `receive.mjs receive --job <job>` で検査とコピーをし、以降はキットの手順どおりに進めます（Blender で形・向き・材質を確認、取得記録、登録）。

MCP のモデル ID は UUID なので、`prepare` の `--model` にそのまま渡せます。

## 工程ごとの対応

| 工程 | ブラウザでの操作（キット） | MCP での操作 |
| --- | --- | --- |
| 候補 | 4方向マルチビュー、Smart Mesh P2.0、四角面、25,000、生成数4 | 各方向の画像を送る → `tripo_multiview_to_model`（`front`・`left`・`right`・`back`、`family: smart_mesh`、`model_version: Nexus-v2.0-20260801`（P2）、`quad: true`、`face_limit: 25000`、`texture: true`）→ 候補ごとに FBX を書き出して受け取る → `candidates` で登録 |
| セグメンテーション | 採用モデルを GLB（三角面）で書き出し、再アップロードして向きを確かめ、粗めのセグメンテーション | GLB を送る → `tripo_import_model`（向きを確かめ、横向きなら回転付きで入れ直す）→ `tripo_segment_model`（`segmentation_granularity: simple`＝粗め）→ 部品一覧を確かめて FBX を書き出して受け取る |
| Smart UV | グループごとの FBX をアップロードし、X=0°・Y=90°・Z=0° で正面に合わせて Smart UV | FBX を送る → `tripo_import_model`（Y 軸 90° の回転を付ける）→ 向きを確かめる → `tripo_uv_unwrap` |
| 再テクスチャ | 正面・背面の参照画像、4K、Remove Lighting は設定どおり | 正面・背面の PNG を送る → `tripo_texture_model`（UV 済みのモデル、`images` の正面・背面、`texture_quality: detailed`＝4K、Remove Lighting に当たる `delight` は `production.settings.removeLighting`）→ FBX を書き出して受け取る |
| リグ | 頭＋体の FBX をアップロードし、X=0°・Y=90°・Z=0° で正面に合わせ、スケルトンプリセット VRM でリグ、骨のプレビューを確認 | FBX を送る → `tripo_import_model`（Y 軸 90° の回転を付ける）→ 向きを確かめる → `tripo_rig_model`（`topology: biped`、`spec: vrm`）→ 骨を含む FBX を書き出して受け取る |

### アップロード時の向き

キット 1.1.1 は、キットが書き出した FBX を Tripo にアップロードするとき、「最適な角度を見つける」画面で **X=0°、Y=90°、Z=0°** にするよう求めています（0° のままだと横向きになる）。セグメンテーション用の GLB は、画面で確かめて横向きなら Y=90° にします。MCP にはこの画面がないので、`tripo_import_model` の `transform_matrix`（4×4 行列を16個の数で渡す）で Y 軸まわり 90° の回転を付けます。

- 行列の並び（行優先か列優先か）と、Studio の「Y=90°」がどちら向きの回転かは、まだ確かめられていません（2026年11月時点）。候補は次の2つで、互いに逆向きの回転です。
  - A: `[0,0,1,0, 0,1,0,0, -1,0,0,0, 0,0,0,1]`
  - B: `[0,0,-1,0, 0,1,0,0, 1,0,0,0, 0,0,0,1]`
- **有料の処理の前に向きを確かめます。** インポートはクレジットを使いません。インポート後に `tripo_get_model_asset` の `model_url`（GLB。書き出しの回数にも数えられない）を `tripo_mcp_transfer.sh get` で取得し、Blender で読んで正面・上下を元のモデルと比べます。Meshopt 圧縮で読めなければ、Tripo 公式 Skill の手順（glTF Transform で展開）を使います。後ろ向きなら、もう一方の行列で、新しい `idempotency_key` を使ってインポートし直します。
- 正しかった行列は作業ログに残し、同じ制作の以降のアップロードに使います。それでも、アップロードごとに有料の処理の前に向きを確かめます（キットもアップロードのたびに確認を求めている）。
- セグメンテーション用の GLB は、まず回転なしでインポートして確かめ、横向きなら回転付きでインポートし直します。FBX での結果を根拠に、GLB にも無条件で同じ回転を付けません（キットの規則）。
- ローカルで回したモデルに重ね掛けしません。返却物の向きは別に確かめ、キットの `returns` の `rotation` に同じ値をそのまま書きません（キットの規則）。

### 候補

- **生成数**: `tripo_multiview_to_model` には生成数の指定がありません（2026年11月時点）。1タスクで何候補返るか（`model_ids` の数）を最初の1件で確かめ、足りない分を同じ入力・別のキーで、前のタスクが終わってから順に投げます。
- **面数**: `face_limit` を省略すると、Smart Mesh は 500 面になります。必ず `face_limit: 25000` を指定します。
- **費用**: 投げる前に頭・体×4候補の合計を見積もり、上限に収まるか確かめます（公式の参考値は 2026年11月時点で、P2 が1回 100 クレジット、2K テクスチャが +10）。
- **テクスチャ品質**: 候補のテクスチャは形を比べるためのもので、素材化で 4K に作り直します。ユーザーと決めた値がなければ `standard`（2K）にします。
- **方向**: キットの方向名は本人基準です（本人の左が `left`）。MCP の `left`・`right` がどちらの基準かは、ツール説明に書かれていません（2026年11月時点）。投げる前に、ブラウザ版で本人の左の画像をどの枠に入れていたかをユーザーに確認し、同じ対応で渡します。取り違えると、左右が反転した候補にクレジットを使います。
- 取得記録には、候補ごとの `model_id`・`task_id`・元画像の対応を残します。

### セグメンテーション以降

- 部品一覧は `tripo_get_model_asset` の `parts_known`・`part_names` で確かめます。`parts_known: false` なら、部品に依存する次の操作に進みません。
- 返却物の向きは従来どおり候補・基準と重ねて比べます（ブラウザ版でも Z 軸 90° 回転して戻ったことがある）。
- `tripo_uv_unwrap` の説明は「UV を展開する」だけで、Studio の Smart UV と同じ処理かは書かれていません（2026年11月時点）。最初に使うときはユーザーにそう伝え、MCP で試すか、その操作だけブラウザで行うかを決めてもらいます。MCP で試したら、返ってきた UV を Blender で確かめます。
- 再メッシュ・ポリゴン削減（`tripo_remesh_model`、`tripo_smart_low_poly_model`）は使いません（キットの規則）。
- アップロードしたモデルの向きは、下の「アップロード時の向き」で確かめてから有料の処理を投げます。

### リグ

- **骨の種類は `spec: vrm`**: キット 1.1.1 はスケルトンプリセット VRM のリグを求めています（Studio の「リグ」タブ →「スケルトンプリセット」→「VRM」に当たる）。`topology: biped` と合わせて指定し、作業ログに「リグ: VRM」と「書き出し: FBX・Blender プリセット」を分けて残します。VRM 以外で作った既存の返却物は取り込まず、骨名の付け替えで代用しません（キットの規則）。1.1.0 以前の制作例は Mixamo 形式でした。
- 正面を向いていないと骨がずれます（[落とし穴集](pitfalls.md)）。下の「アップロード時の向き」で正面・上下を確かめてから `tripo_rig_model` を投げます。返ってきた骨の前後・左右・上下も、元の頭＋体と比べて確かめます。
- 返ってきた骨は、Blender で読んで位置を確かめてから（`<skill>/scripts/inspect_rig.py`、背景レンダー）キットの `import-bones.mjs` に渡します。リグ付きの返却物に `rotate_fbx.py` は使いません。

## 公式ドキュメントにある注意

この Skill の制作ではまだ起きていませんが、Tripo 公式の Skill とツールの説明に書かれている注意です。

- MCP で書き出したモデルは、原点が底面中央になります。ブラウザ版の書き出しと原点や向きが違う可能性があるので、MCP で最初に受け取ったモデルは、候補や基準と重ねて位置・向きを比べ、違いをログに残します。
- `model_url` で返る GLB は Meshopt 圧縮のことがあり、Blender でそのまま読めない場合があります。キットへは `tripo_export_model` の FBX で渡します。

## 参考

- Tripo Studio MCP 公式リポジトリ（導入手順、公式 Skill、クレジット規則）: https://github.com/Tripo-Developer/Tripo-Studio-MCP
- Tripo Studio MCP の案内: https://studio.tripo3d.ai/ja/mcp
