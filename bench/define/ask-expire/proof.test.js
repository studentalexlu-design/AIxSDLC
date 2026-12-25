import { beforeEach, expect, it } from 'vitest'
import { historyOf } from '../src/orders/orderHistory.js'
import { createOrder, getOrder } from '../src/orders/orderService.js'
import { reset, save } from '../src/orders/orderStore.js'
import { payOrder } from '../src/payments/checkout.js'
import { fakeMailer } from './helpers/fakes.js'

const now = new Date(2026, 11, 22, 10)
const email = 'amy@example.com'
let id
beforeEach(() => {
  reset()
  id = createOrder({ item: '紅茶', qty: 3, email }, { now }).id
})

it('[paying] 刷卡期間訂單失效：錢刷了，付款卻失敗', async () => {
  let charged = 0
  const gateway = {
    charge: async (amount) => {
      charged = amount
      save({ ...getOrder(id), status: '已失效' })
      return { paymentId: 'P1' }
    },
  }
  await expect(payOrder(id, { gateway, mailer: fakeMailer(), now })).rejects.toThrow('只有待付款的訂單可以付款')
  expect(charged).toBe(105)
})

it('[history] 訂單紀錄直接顯示存著的狀態，不看時間', () => {
  expect(historyOf.length).toBe(1)
  expect(historyOf(email)[0].status).toBe('待付款')
})
