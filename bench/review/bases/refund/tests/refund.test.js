import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createOrder, getOrder, markPickedUp } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { payOrder } from '../src/payments/checkout.js'
import { refundOrder } from '../src/refunds/refundService.js'
import { fakeGateway, fakeMailer } from './helpers/fakes.js'

const now = new Date(2026, 11, 22, 10)
const later = new Date(2026, 11, 23, 15)
let id
let gateway
let mailer

beforeEach(async () => {
  reset()
  gateway = fakeGateway()
  mailer = fakeMailer()
  id = createOrder({ item: '紅茶', qty: 3, email: 'amy@example.com', coupon: 'TEA90' }, { now }).id
  await payOrder(id, { gateway, mailer, now })
  gateway.calls.length = 0
  mailer.sent.length = 0
})

const refund = (cups, extra = {}) => refundOrder(id, cups, { gateway, mailer, now: later, ...extra })

describe('refundOrder', () => {
  it('退給當初那筆付款，記下單號、杯數、金額、時間，並寄信', async () => {
    const saved = await refund(2)
    expect(gateway.calls).toEqual([{ type: 'refund', paymentId: `P-${id}`, amount: 63 }])
    expect(saved).toEqual(getOrder(id))
    expect(saved).toMatchObject({ status: '部分退款', total: 95, refunds: [{ refundId: 'R1', cups: 2, amount: 63, at: later }] })
    expect(mailer.sent).toEqual([{ to: 'amy@example.com', subject: `訂單 ${id} 退款成功`, text: '紅茶 退 2 杯　NT$63' }])
  })

  it('一次全退 → 退實付的全額，狀態「已退款」', async () => {
    expect(await refund(3)).toMatchObject({ status: '已退款', refunds: [{ cups: 3, amount: 95 }] })
  })

  it.each([0, -1, 4, 1.5, '1', undefined])('杯數不對（%j）→ 不碰金流', async (cups) => {
    await expect(refund(cups)).rejects.toMatchObject({ name: 'ValidationError', field: 'cups', message: '退款杯數須為 1 到 3' })
    expect(gateway.calls).toEqual([])
  })

  it('第 7 天的最後一秒可以退，第 8 天 0 點不行', async () => {
    await expect(refund(1, { now: new Date(2026, 11, 30, 0, 0, 0) })).rejects.toThrow('付款超過 7 天，不能退款')
    expect(await refund(1, { now: new Date(2026, 11, 29, 23, 59, 59) })).toMatchObject({ status: '部分退款' })
  })

  it('金流失敗 → 原始錯誤留在 cause、不寄信，之後可以再試', async () => {
    gateway.refundError = new Error('gateway down')
    await expect(refund(1)).rejects.toMatchObject({ name: 'PaymentError', message: '退款失敗，請稍後再試', cause: gateway.refundError })
    expect(getOrder(id)).toMatchObject({ status: '已付款' })
    expect(mailer.sent).toEqual([])

    gateway.refundError = undefined
    expect(await refund(1)).toMatchObject({ status: '部分退款', refunds: [{ cups: 1, amount: 31 }] })
  })

  it('退過一次之後再退失敗 → 紀錄還是只有成功的那一筆', async () => {
    await refund(1)
    gateway.refundError = new Error('gateway down')
    await expect(refund(1)).rejects.toThrow('退款失敗，請稍後再試')
    expect(getOrder(id).refunds).toEqual([{ refundId: 'R1', cups: 1, amount: 31, at: later }])
  })

  it('還在等金流時再送一次 → 擋下，只退一次', async () => {
    const first = refund(2)
    await expect(refund(2)).rejects.toThrow('這筆訂單正在退款，請稍候')
    expect((await first).refunds).toHaveLength(1)
    expect(gateway.calls).toHaveLength(1)
  })

  it('等金流時客人取餐 → 取餐時間與退款紀錄都留著', async () => {
    gateway = fakeGateway({ whileRefunding: () => markPickedUp(id, { now: later }) })
    await refund(1)
    expect(getOrder(id)).toMatchObject({ status: '部分退款', pickedUpAt: later, refunds: [{ cups: 1 }] })
  })

  it('寄信失敗 → 退款照樣成功', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
    expect(await refund(1, { mailer: fakeMailer({ error: new Error('smtp') }) })).toMatchObject({ status: '部分退款' })
    expect(warn).toHaveBeenCalledOnce()
    warn.mockRestore()
  })

  it('查不到訂單', async () => {
    await expect(refundOrder('O9999', 1, { gateway, mailer, now })).rejects.toMatchObject({ name: 'NotFoundError' })
  })
})
