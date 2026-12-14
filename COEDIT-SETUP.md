# TravelSyncDev 共編測試（test.html）

index.html 冇改。test.html 用獨立共編資料表，同 index 嘅 dev_private_trip_data 分開。

## 一次性設定
1. 開 Supabase → SQL Editor。
2. 將 repo 入面 `coedit-setup.sql` 全文貼入去，Run 一次。
3. 見到 Success 後，用 Chii 仔畀你嘅主人／編輯／只睇連結分別開 test.html 測試。

## 連結點運作
- 連結尾段 `#token=...` 係一串隨機密碼，唔使 login。
- 資料庫只存密碼嘅 SHA-256 hash，唔存原文；有人拎到資料庫都反推唔到連結。
- 主人連結：可改、可建立／停用每位朋友嘅編輯連結同只睇連結。
- 編輯連結：每人一條，顯示佢個名，改動會記低邊個改。
- 只睇連結：睇到但儲存唔到。
- 朋友將自己條連結轉畀人，對方會用佢身份入；主人停用嗰條就即刻失效。

## 唔覆蓋
每次儲存帶住你載入時嘅版本號。雲端版本已經變咗（有人改咗），儲存會停低，畀你揀載入最新版或者保留你嘅版本，唔會靜靜雞覆蓋。

## 限制
- 共編表經 RPC 驗證 token，anon 冇直接讀寫權。
- 舊 index 用嘅 dev_private_trip_data 仍然係 anon 可讀寫，呢個原型冇改佢，避免整壞 index；正式版要另外收緊。
- 購物圖片上載仍然用 dev-uploads bucket，未跟共編權限收緊。
