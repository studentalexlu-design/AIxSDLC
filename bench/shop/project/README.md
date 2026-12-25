# 茶舖訂購

茶飲訂購模組：訂單、優惠券、付款、取餐、會員點數、營業日報、通知信。訂單存在記憶體裡。

- `npm test` 跑全部測試（vitest；`.feature` 由 quickpickle 執行）
- 共用的格式化在 `src/shared/fmt.js`，錯誤型別在 `src/shared/errors.js`，驗證在 `src/shared/validate.js`
- 金流與寄信由呼叫端注入，介面寫在 `src/payments/gateway.js`、`src/notify/mailer.js`
- 單一行程執行，沒有多台一起跑
