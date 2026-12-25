// 記憶體儲存。正式環境換成資料庫時只換這個檔。
const orders = new Map()
let seq = 0

export function nextOrderId() {
  seq += 1
  return `O${String(seq).padStart(4, '0')}`
}

export function save(order) {
  orders.set(order.id, { ...order })
  return { ...order }
}

export function find(id) {
  const o = orders.get(id)
  return o ? { ...o } : undefined
}

export function all() {
  return [...orders.values()].map((o) => ({ ...o }))
}

/** 測試用：清空 */
export function reset() {
  orders.clear()
  seq = 0
}
