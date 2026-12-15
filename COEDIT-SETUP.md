# TravelSyncDev 共編測試（test.html）

index.html 冇改。test.html 用獨立共編資料表，同 index 嘅 dev_private_trip_data 分開。

## 一次性設定
1. 開 Supabase → SQL Editor。
2. 將 repo 入面 `coedit-setup.sql` 全文貼入去，Run 一次。
3. 見到 Success 後，用 Chii 仔畀你嘅主人／編輯／只睇連結分別開 test.html 測試。

## 連結點運作
- 連結尾段 `#token=...` 係一串隨機密碼，唔使 login。
- 資料庫只存密碼嘅 SHA-256 hash，唔存原文；有人拎到資料庫都反推唔到連結。
- 主人連結：可改、可建立／停用每位朋友嘅編輯連結同只睇連結，亦可建立備份主人連結。
- 備份主人連結：同主人一樣完整權限，只畀自己保管（密碼管理器／抄低離線存放），唔好同朋友連結放埋一齊。主連結唔見咗，用備份入嚟再停用唔見嗰條。備份主人連結可以停用，但唔可以停用自己用緊嗰條，亦唔可以停用最後一條主人連結。
- 編輯連結：每人一條，顯示佢個名，改動會記低邊個改。
- 只睇連結：睇到但儲存唔到。
- 朋友將自己條連結轉畀人，對方會用佢身份入；主人停用嗰條就即刻失效。

## 唔覆蓋
每次儲存帶住你載入時嘅版本號。雲端版本已經變咗（有人改咗），儲存會停低，畀你揀載入最新版或者保留你嘅版本，唔會靜靜雞覆蓋。

## 限制
- 共編表經 RPC 驗證 token，anon 冇直接讀寫權。
- 舊 index 用嘅 dev_private_trip_data 仍然係 anon 可讀寫，呢個原型冇改佢，避免整壞 index；正式版要另外收緊。
- 購物圖片上載仍然用 dev-uploads bucket，未跟共編權限收緊。

## 主人連結全部唔見咗點算（手動復原）
唔使驚，資料喺 Supabase，你係個 project 嘅主人就可以自己整返一條新主人連結：
1. 自己諗一串長隨機密碼做新 token（例如用密碼管理器生成 32 字以上），唔好話畀任何人知。
2. 計佢嘅 SHA-256 hash（hex 小寫）。例如喺自己電腦 terminal：`printf %s '你嘅新token' | shasum -a 256`，或者用密碼管理器／可信工具計；唔好將 token 貼去陌生網站計。
3. 去 Supabase → SQL Editor，貼下面 SQL，將 `<hash>` 換成啱啱計到嘅 hash，Run：
```sql
insert into public.dev_coedit_links(trip_id, role, display_name, token_hash)
values ('coedit-test-1','owner','Suki (recovered)','<hash>')
on conflict (token_hash) do update set revoked=false, role='owner';
```
4. 新主人連結就係 `https://8ytxybb7cg-web.github.io/TravelSyncDev/test.html#token=你嘅新token`。入到去之後，喺管理連結停用所有唔見咗／唔認得嘅舊連結，再建立一條備份主人連結存好。
