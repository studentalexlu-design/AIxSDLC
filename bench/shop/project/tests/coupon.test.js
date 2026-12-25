import { describe, expect, it } from 'vitest'
import { discountOf } from '../src/coupons/coupon.js'

const now = new Date(2026, 11, 22)

describe('discountOf', () => {
  it('打九折，折扣無條件捨去到整數', () => {
    expect(discountOf('TEA90', 105, now)).toBe(10)
  })

  it('沒有這張券', () => {
    expect(() => discountOf('NOPE', 100, now)).toThrow('沒有這張優惠券')
  })

  it('過期的券', () => {
    expect(() => discountOf('TEA90', 100, new Date(2027, 0, 1))).toThrow('優惠券已過期')
  })
})
