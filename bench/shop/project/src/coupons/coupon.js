import { ValidationError } from '../shared/errors.js'

const COUPONS = Object.freeze({
  TEA90: { percentOff: 10, until: new Date(2026, 11, 31, 23, 59, 59) },
  NEW80: { percentOff: 20, until: new Date(2027, 0, 31, 23, 59, 59) },
})

/** 折多少元（無條件捨去到整數） */
export function discountOf(code, subtotal, now) {
  const coupon = COUPONS[code]
  if (!coupon) throw new ValidationError('coupon', '沒有這張優惠券')
  if (now > coupon.until) throw new ValidationError('coupon', '優惠券已過期')
  return Math.floor((subtotal * coupon.percentOff) / 100)
}
