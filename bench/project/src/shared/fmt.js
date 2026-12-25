// 金額與日期的顯示格式（發票、通知信共用）

const moneyFormat = new Intl.NumberFormat('en-US', { maximumFractionDigits: 0 })

/** 1234 → "NT$1,234" */
export function money(amount) {
  return `NT$${moneyFormat.format(amount)}`
}

/** Date → "2026/12/22"（本地時間） */
export function ymd(date) {
  const y = date.getFullYear()
  const m = String(date.getMonth() + 1).padStart(2, '0')
  const d = String(date.getDate()).padStart(2, '0')
  return `${y}/${m}/${d}`
}
