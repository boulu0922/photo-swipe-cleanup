# 照片滑滑整理（PhotoSwipeCleanup）

自己用的 iPhone 照片整理 App，不需要 Mac：程式碼放上 GitHub，由 GitHub 的雲端 Mac 編譯，再用 Windows 電腦側載到 iPhone。

## 功能

- 右滑（或按 ♥「保留」）：保留，不再重複出現
- 左滑（或按 ✕「刪除」）：先加入待刪除清單，**不會馬上刪除**，結束整理確認後才刪
- 上滑（或按 ★「超級喜歡」）：保留，並另外存進 iPhone 相簿的「超級喜歡」相簿（相簿只是分類，不佔額外 iCloud 空間）
- 復原上一張、整理進度自動保存（關掉 App 也不會消失）
- 範圍可切換「全部照片／螢幕截圖」，順序可切換最舊／最新優先
- 按「結束整理」會顯示本次結果，並詢問是否確定從 iPhone 與 iCloud 刪除待刪除照片；選「稍後再說」不會刪除，清單會保留，下次打開會再提醒
- 照片只在 iPhone 上處理，不上傳任何伺服器

## 刪除前一定要知道

- 如果「iCloud 照片」有開啟，iPhone 與 iCloud 是同一份相簿：刪除會同步到 iCloud 和其他登入同一帳號的裝置，不能只刪手機、保留 iCloud。
- 一般情況下，刪除的照片會先進「最近刪除」保留 30 天，而且不計入 iCloud 空間。
- **如果 iCloud 用量已經超過上限，刪除的照片可能立即永久刪除、無法從「最近刪除」復原。** 第一次請先拿 1～3 張不要的截圖測試，確認流程沒問題再大量整理。

## 第一步：把程式放上 GitHub

1. 到 https://github.com 註冊帳號（如果還沒有）。
2. 右上角「＋」→「New repository」，名稱填 `photo-swipe-cleanup`，選 **Public**（公開的程式碼不含你的照片、密碼或個人資料；公開儲存庫的雲端編譯分鐘數免費，私人儲存庫會扣免費額度），按「Create repository」。
3. 在 Windows 安裝 GitHub Desktop（https://desktop.github.com），登入後選「Clone a repository」，選剛才建立的 `photo-swipe-cleanup`，記下它存在電腦哪個資料夾。
4. 把這個壓縮包解壓縮後，**裡面的全部檔案和資料夾**（包括隱藏的 `.github` 資料夾）複製到第 3 步那個資料夾裡。
   - 如果看不到 `.github`：在檔案總管上方「檢視」→「顯示」→ 勾選「隱藏的項目」。
5. 回到 GitHub Desktop，左下角 Summary 填 `first version`，按「Commit to main」，再按上方「Push origin」。

## 第二步：在 GitHub 雲端編譯

1. 用瀏覽器打開你的 GitHub 儲存庫，點上方「Actions」分頁。
2. 左邊選「Build iOS IPA」，右邊按「Run workflow」→ 綠色「Run workflow」。
3. 等幾分鐘，看到綠色勾勾就是編譯成功。點進那次執行紀錄，拉到最下面「Artifacts」，下載 `PhotoSwipeCleanup-unsigned-ipa`。
4. 解壓縮下載的檔案，裡面就是 `PhotoSwipeCleanup-unsigned.ipa`。

如果出現紅色叉叉：點進去看哪一步失敗，把錯誤畫面截圖傳給 Muse，不要自己亂改。

## 第三步：用 Windows 側載到 iPhone（AltStore）

免費 Apple ID 簽署的 App 每 7 天要重新整理一次，AltStore 可以在同一個 Wi-Fi 下自動整理。

1. 在 Windows 從 Apple 官方網站安裝 iTunes 與 iCloud（不要用 Microsoft Store 版本，AltStore 需要官方版才能登入驗證）。
2. 到 https://altstore.io 下載 AltServer for Windows，安裝後執行；它會出現在右下角系統匣。
3. iPhone 用傳輸線接上電腦，解鎖，跳出「信任這台電腦」按「信任」。
4. 點系統匣的 AltServer 圖示 →「Install AltStore」→ 選你的 iPhone → 輸入你的 Apple ID 與密碼。
   - 密碼只在你自己的電腦上輸入，**不要傳給任何人，也不要寫進 GitHub**。
   - 擔心的話，可以另外註冊一個免費 Apple ID 專門用來簽署，不必用主要帳號。
5. iPhone 上會出現 AltStore。第一次打開如果被擋：到「設定 → 一般 → VPN 與裝置管理」，點你的 Apple ID →「信任」。如果系統要求開啟「開發者模式」：到「設定 → 隱私權與安全性 → 開發者模式」開啟，手機會重新開機。
6. 把 `PhotoSwipeCleanup-unsigned.ipa` 傳到 iPhone（例如用 iCloud Drive 網頁版上傳，或用傳輸線放進「檔案」App）。
7. 打開 iPhone 上的 AltStore → 下方「My Apps」→ 左上角「＋」→ 選剛才的 `.ipa` 檔，等待安裝完成。
8. 之後保持 Windows 電腦開著 AltServer、iPhone 連同一個 Wi-Fi，AltStore 會在 7 天到期前自動重新整理；也可以隨時打開 AltStore 手動按重新整理。

替代方案：Sideloadly（https://sideloadly.io）操作更簡單，傳輸線接上、把 `.ipa` 拖進去、輸入 Apple ID 就能安裝；但每 7 天要自己重新安裝一次（App 裡的整理進度會保留）。

## 第一次使用

1. 打開「照片滑滑整理」，按「允許讀取照片」→ 選「允許取用所有照片」。
2. 先切到「螢幕截圖」，拿幾張不要的截圖練習：左滑、右滑、上滑、復原都試一次。
3. 按「結束整理」，確認待刪除清單正確後再按刪除；系統還會再跳一次確認視窗。
4. 到「照片」App 的「最近刪除」確認照片有進去（若 iCloud 已超過上限，可能直接永久刪除），再看 iCloud 空間是否有釋出。

## 之後想改程式

改完檔案後，在 GitHub Desktop 按 Commit → Push，GitHub 會自動重新編譯；下載新的 `.ipa`，用 AltStore 再安裝一次即可，整理進度會保留。

## 需求

- iPhone：iOS 17 以上
- Windows 電腦（安裝與每週自動重新整理用）
- GitHub 帳號、Apple ID（免費即可）
