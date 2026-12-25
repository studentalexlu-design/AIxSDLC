// 品項與單價（新台幣）
export const MENU = Object.freeze({
  珍珠奶茶: 60,
  紅茶: 35,
  烏龍綠: 45,
})

export function priceOf(item) {
  return MENU[item]
}
