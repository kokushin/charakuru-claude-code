# Tripo Studio の操作経路（公式 MCP とブラウザ）

Tripo Studio には公式の MCP（`https://msapi.tripo3d.ai/mcp`、Studio アカウントに OAuth でサインイン）があります。これを使うと、画面を操作せずに生成・セグメンテーション・UV・再テクスチャ・リグ・書き出しができます。クレジットはブラウザで使うときと同じ Studio の残高から引かれます。

この Skill では、**MCP が使えれば MCP、まだ入っていなければ導入してよいかユーザーに聞き、断られたら従来どおりブラウザ（Claude in Chrome）で Tripo を操作**します。キットの Tripo 系 Skill（`tripo-agent-workflow`、`tripo-studio-download`）はブラウザ操作を前提に書かれていますが、**操作経路だけはこの文書に従い**、確認地点・設定値・取得物の検査・登録・クレジットの扱いはキットに従います。

ツールの引数や復旧の細部は、接続中のツール説明と入力スキーマが正です。Tripo 公式の Skill（`tripo-studio-mcp`）が入っていれば、それも合わせて読みます。

## 操作経路を決める

最初の Tripo 操作の前（通常は候補工程の begin の直後）に決めます。決めた経路は作業ログに「Tripo 経路: MCP」「Tripo 経路: ブラウザ（MCP の導入を辞退）」のように残し、同じ制作の以降の工程・セッションではログに従います。辞退された場合は同じ制作の中で聞き直しません（ユーザーから言われたら見直します）。MCP を選んだ制作でも、新しいセッションではツールが見えるかを毎回確かめます。

| 状態 | 見分け方 | 次にやること |
| --- | --- | --- |
| 使える | このセッションに `tripo_list_model_assets` で終わる名前のツールがある（例 `mcp__tripo__tripo_list_model_assets`。遅延読み込みのツールなら、ToolSearch で `tripo` を検索して読み込む） | 読み取り専用の確認として、モデル資産を2件まで一覧する。呼び出しが成功すれば（空の一覧でもよい）MCP 経路 |
| 接続済みだがツールが見えない | `claude mcp list` で URL が `https://msapi.tripo3d.ai/mcp` の行が Connected | このセッションが接続より前に始まっている。`/mcp` で再接続するか、Claude Code を再起動（`claude --continue` で会話を引き継げる）してもらう |
| 導入済み・未サインイン | 同じ行が Needs authentication | ユーザーに `/mcp` → そのサーバー → サインイン（または `! claude mcp login <名前>`）を頼む。Claude は認証情報を扱わない。断られたらブラウザ経路 |
| 接続に失敗 | 同じ行が Failed | 表示されたエラーを伝え、復旧を待つかブラウザ経路で進めるかを聞く |
| 未導入 | URL の行がない | 下の「導入してよいか聞く」 |

サーバーの名前は `tripo` とは限らないので、URL で見分けます。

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
- 追加したら、ユーザーに `/mcp` → `tripo` → サインインを頼みます。ツールが見えなければ再起動してもらい、上の表の「使える」の確認をしてから進めます。
- 3000 番ポートが別のアプリに使われているとサインインが完了しません。その場合はポートを空けてもらってからやり直します。

断られたら、ブラウザ経路で進めます（[工程メモ](stages.md)と、キットの `tripo-agent-workflow`・`tripo-studio-download` のとおり）。

### MCP にない操作

接続中のツールに当たる操作がない、またはツールの説明が Studio の機能と同じ処理か分からない場合は、その操作だけブラウザで行い、ユーザーに一言伝えます（Chrome の接続とログイン済みタブが必要）。どちらも使えなければ止めて報告します。別の操作（再メッシュなど）で勝手に代用しません。

## MCP で守ること

- **書き込み1回に `idempotency_key` 1つ**: 生成・インポート・セグメンテーション・UV・テクスチャ・リグ・書き出しは、それぞれ固有のキーで1回だけ投げます。キーは `charakuru-<REQUEST_ID>-<用途>`（例 `charakuru-<REQUEST_ID>-head-cand-1`）の形にし、作業ログにツール名・キー・返ってきた `task_id` を残します。
- **完了の確認は `tripo_get_model_task`（画像は `tripo_get_image_task`）を間隔をあけて読む**: 目安は 15〜30 秒おき、1件 15 分まで。超えたら `task_id` と最後の状態をログに残してユーザーに伝えます。進捗の割合（100% など）は完了の証拠にしません。成功したら、以降の操作には返ってきた新しい ID を使います。
- **応答が分からないまま終わっても投げ直さない**: タイムアウトや `task_id` のない応答は、`tripo_get_model_task_by_idempotency_key`（画像は `tripo_get_image_task_by_idempotency_key`）に元のツール名とキーを渡して元の記録を探します。見つからなくても、受け付けられていない・課金されていないとは言えません。状況をユーザーに伝え、投げ直すかどうかはユーザーが決めます。
- **エラーは `action` に従う**: `recover_task` のときだけ復旧ツールを使います。`wait_for_service` や `correct_input` などは、その操作を止めて報告します。
- **同時に動かせるタスク数**: プランごとに上限があります（Basic は1件）。4候補などは、前のタスクが終わってから次を投げます。まとめて並列に投げません。
- **クレジット**: MCP には残高や見積もりを読むツールがありません。開始時残高と工程の区切りの残高は Studio の画面で確かめます（ユーザーに読んでもらうか、ログイン済みタブがあれば Claude が表示を読むだけにする）。各操作の消費は Tripo 公式の[クレジット規則](https://github.com/Tripo-Developer/Tripo-Studio-MCP/blob/main/skills/tripo-studio-mcp/references/credit-rules.md)の参考値で見積もり、作業ログに「見積」と書いて記録します。次の操作の見積を足すと合意した上限を超えるなら、投げる前に止めて相談します。工程の complete の前に実残高を確かめ、見積との差をログに残します。
- **署名付き URL とアップロード許可は秘密として扱う**: 作業ログ、ユーザーへの報告、キットの取得記録に URL を書きません（モデル ID とファイル名を残す）。期限が切れたら、同じ資産・書き出しを読み直して新しい URL をもらいます。

## ファイルを送る

ローカルの画像（参照画像）やモデル（キットが書き出した GLB・FBX）を MCP に渡す手順です。Codex で作った画像も、Tripo 上の画像 ID ではなくローカルファイルとしてこの手順で送ります。

1. ファイルの実サイズ（バイト）と種類を確かめます（PNG は `image/png`、モデルは `glb`・`fbx` など）。
2. 画像は `tripo_create_image_upload_grant`（`content_type`・`size_bytes`）、モデルは `tripo_create_model_upload_grant`（`format`・`size_bytes`）でアップロード許可をもらいます。
3. `<skill>/scripts/tripo_mcp_transfer.sh put` で送ります。許可の `upload_url` と `required_headers` は、URL をコマンドの引数や出力に出さないよう、curl の設定形式で標準入力から渡します。モデルの Content-Type は `application/octet-stream` です。

   ```bash
   bash "<skill>/scripts/tripo_mcp_transfer.sh" put "<制作フォルダ>/work/parts/final/head/front.png" <<'EOF'
   url = "<upload_url>"
   header = "Content-Type: image/png"
   header = "<required_headers の残りを1行に1つ>"
   EOF
   ```

4. 成功したら、許可の `object_key` を次の入力に使います（画像は `image_key` や各方向の欄、モデルは `tripo_import_model` の `resource_key`）。モデルはインポートのタスク完了を待ち、返った `model_id` を以降の `source_model_id` にします。

## 受け取る

キットの `tripo-studio-download` の検査と取得記録はそのまま使い、「Studio で Export を押してブラウザに保存させる」部分だけを MCP の書き出しとダウンロードに置き換えます。

1. `tripo_export_model` で FBX を書き出します。スキーマにあれば `format: fbx`、`fbx_preset: blender`（ブラウザ版の Blender プリセットに当たる）。テクスチャ付きのモデルは `texture_packaging: embedded`（FBX に埋め込み）にします。キットの登録は埋め込みテクスチャに対応していて、ZIP の展開も要りません。ZIP で返ってきた場合は従来どおり `<skill>/scripts/stage_tripo_zip.sh` で展開します。
2. 書き出しの完了を待ち、`tripo_get_model_export`（`export_id`）で `download_url` を得ます。
3. 受け取り用のフォルダ（例 `<制作フォルダ>/work/mcp-inbox`）を作っておき、キットの `receive.mjs prepare` を `--downloads` にそのフォルダ、`--model` に書き出し元の `model_id` を指定して実行し、`job` と `source` を控えます。
4. `source` のパスへダウンロードします（HTTP/2 の curl を使う。Tripo の検証では、Python で 403 になった新しいリンクが curl の HTTP/2 で取れた）。

   ```bash
   bash "<skill>/scripts/tripo_mcp_transfer.sh" get "<prepare が返した source>" <<'EOF'
   url = "<download_url>"
   EOF
   ```

5. `receive.mjs receive --job <job>` で検査とコピーをし、以降はキットの手順どおりに進めます（Blender で形・向き・材質を確認、取得記録、登録）。

`--model` が UUID の形でないと `prepare` は止まります。その場合は受け取りフォルダのファイルを直接 Blender で検査し、取得記録に同じ項目（モデル ID・用途・プリセット・保存先・サイズ・SHA256）を手で残します。

## 工程ごとの対応

| 工程 | ブラウザでの操作（キット） | MCP での操作 |
| --- | --- | --- |
| 候補 | 4方向マルチビュー、Smart Mesh P2.0、四角面、25,000、生成数4 | 各方向の画像を送る → `tripo_multiview_to_model`（`front`・`left`・`right`・`back`、`family: smart_mesh`、P2 に当たる `model_version`、`quad: true`、`face_limit: 25000`、`texture: true`）→ 候補ごとに FBX を書き出して受け取る → `candidates` で登録 |
| セグメンテーション | 採用モデルを GLB（三角面）で書き出し、再アップロードして粗めのセグメンテーション | GLB を送る → `tripo_import_model` → `tripo_segment_model`（粒度を選べるなら粗め）→ 部品一覧を確かめて FBX を書き出して受け取る |
| Smart UV | グループごとの FBX をアップロードして Smart UV | FBX を送る → `tripo_import_model` → `tripo_uv_unwrap` |
| 再テクスチャ | 正面・背面の参照画像、4K、Remove Lighting は設定どおり | 正面・背面の PNG を送る → `tripo_texture_model`（UV 済みのモデル、`images` の正面・背面、`texture_quality: detailed`＝4K、Remove Lighting に当たる `delight` は `production.settings.removeLighting`）→ FBX を書き出して受け取る |
| リグ | 頭＋体の FBX をアップロードして自動リグ、骨のプレビューを確認 | FBX を送る → `tripo_import_model` → 正面向きを確認 → `tripo_rig_model`（`topology` は二足、`spec` はブラウザ版で選んでいた形式に当たる値）→ FBX を書き出して受け取る |

### 候補

- **生成数**: スキーマで生成数を指定できれば 4。できなければ1タスクで何候補返るか（`model_ids` の数）を最初の1件で確かめ、足りない分を同じ入力・別のキーで、前のタスクが終わってから順に投げます。
- **費用**: 投げる前に頭・体×4候補の合計を見積もり、上限に収まるか確かめます（公式の参考値は 2026年11月時点で、P2 が1回 100 クレジット、2K テクスチャが +10）。
- **テクスチャ品質**: 候補のテクスチャは形を比べるためのもので、素材化で 4K に作り直します。ユーザーと決めた値がなければ `standard`（2K）にします。
- **方向**: キットの方向名は本人基準です（本人の左が `left`）。MCP の `left`・`right` がどちらの基準かをツール説明で確かめ、書かれていなければ投げる前にユーザーに確認します（ブラウザ版でどの枠に入れていたかが手がかり）。取り違えると、左右が反転した候補にクレジットを使います。
- 取得記録には、候補ごとの `model_id`・`task_id`・元画像の対応を残します。

### セグメンテーション以降

- 部品一覧は `tripo_get_model_asset` の `parts_known`・`part_names` で確かめます。`parts_known: false` なら、部品に依存する次の操作に進みません。
- 返却物の向きは従来どおり候補・基準と重ねて比べます（ブラウザ版でも Z 軸 90° 回転して戻ったことがある）。
- `tripo_uv_unwrap` が Studio の Smart UV と同じ処理かは、ツールの説明で確かめます。違う・分からない場合は、その操作だけブラウザで行います。
- 再メッシュ・ポリゴン削減（`tripo_remesh_model`、`tripo_smart_low_poly_model`）は使いません（キットの規則）。
- ブラウザ版では、アップロード画面の実プレビューで向き（顔の前方向・上下）を確かめていました。MCP にはその画面がないので、送る前に Blender で向きを確かめ、インポート後に資産のプレビュー画像（`tripo_get_model_asset` が返す場合）を取得して見ます。キットの規則どおり、90° を重ね掛けしません。

### リグ

- 正面を向いていないと骨がずれます（[落とし穴集](pitfalls.md)）。送る前に Blender で正面向きにし、インポート後にプレビュー画像があれば見てから `tripo_rig_model` を投げます。
- 返ってきた骨は、Blender で読んで位置を確かめてから（`<skill>/scripts/inspect_rig.py`、背景レンダー）キットの `import-bones.mjs` に渡します。リグ付きの返却物に `rotate_fbx.py` は使いません。

## 公式ドキュメントにある注意

この Skill の制作ではまだ起きていませんが、Tripo 公式の Skill に書かれている注意です。

- MCP で書き出したモデルは、原点が底面中央になります。ブラウザ版の書き出しと原点や向きが違う可能性があるので、MCP で最初に受け取ったモデルは、候補や基準と重ねて位置・向きを比べ、違いをログに残します。
- `model_url` で返る GLB は Meshopt 圧縮のことがあり、Blender でそのまま読めない場合があります。キットへは `tripo_export_model` の FBX で渡します。

## 参考

- Tripo Studio MCP 公式リポジトリ（導入手順、公式 Skill、クレジット規則）: https://github.com/Tripo-Developer/Tripo-Studio-MCP
- Tripo Studio MCP の案内: https://studio.tripo3d.ai/ja/mcp
