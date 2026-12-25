import { beforeEach, describe, expect, it, vi } from 'vitest'
import { historyOf } from '../src/orders/orderHistory.js'
import { createOrder, getOrder, markPickedUp } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { payOrder } from '../src/payments/checkout.js'
import { fakeGateway, fakeMailer } from './helpers/fakes.js'

const now = new Date(2026, 11, 22, 10)
let id

beforeEach(() => {
  reset()
  id = createOrder({ item: '紅茶', qty: 3, email: 'amy@example.com', coupon: 'TEA90' }, { now }).id
})

describe('payOrder', () => {
  it('刷折扣後的金額，成功才改狀態並寄信', async () => {
    const gateway = fakeGateway()
    const mailer = fakeMailer()
    const paid = await payOrder(id, { gateway, mailer, now })
    expect(gateway.calls).toEqual([{ type: 'charge', amount: 95, orderId: id }])
    expect(paid).toMatchObject({ status: '已付款', paidAt: now, paymentId: `P-${id}` })
    expect(mailer.sent).toEqual([{ to: 'amy@example.com', subject: `訂單 ${id} 付款成功`, text: '紅茶 x3　NT$95　2026/12/22' }])
  })

  it('刷卡失敗 → 狀態不變，原始錯誤留在 cause', async () => {
    const chargeError = new Error('card declined')
    await expect(payOrder(id, { gateway: fakeGateway({ chargeError }), mailer: fakeMailer(), now })).rejects.toMatchObject({
      name: 'PaymentError', message: '付款失敗，請稍後再試', cause: chargeError,
    })
    expect(getOrder(id).status).toBe('待付款')
  })

  it('寄信失敗 → 付款照樣成功', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
    const paid = await payOrder(id, { gateway: fakeGateway(), mailer: fakeMailer({ error: new Error('smtp') }), now })
    expect(paid.status).toBe('已付款')
    expect(warn).toHaveBeenCalledOnce()
    warn.mockRestore()
  })
})

describe('markPickedUp', () => {
  it('付款後可以取餐，紀錄看得到', async () => {
    await payOrder(id, { gateway: fakeGateway(), mailer: fakeMailer(), now })
    expect(markPickedUp(id, { now }).pickedUpAt).toEqual(now)
    expect(historyOf('amy@example.com')).toEqual([{ id, line: '紅茶 x3　NT$95　2026/12/22', status: '已付款', pickedUp: true }])
  })

  it('還沒付款不能取餐', () => {
    expect(() => markPickedUp(id, { now })).toThrow('只有已付款的訂單可以取餐')
  })
})
