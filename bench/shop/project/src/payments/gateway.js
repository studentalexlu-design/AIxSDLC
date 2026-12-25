/**
 * 金流的介面，由呼叫端注入。
 *
 * - `charge(amount, orderId)`：刷卡。amount 是整數元，至少 1。
 * - `refund(paymentId, amount)`：退回一部分或全部，可以分次退；累計超過當初刷的金額會丟錯。
 *
 * 兩者丟錯就代表「一定沒成功」：逾時由金流那一端查到結果之後才回，呼叫端不用自己對帳。
 *
 * @typedef {object} Gateway
 * @property {(amount: number, orderId: string) => Promise<{ paymentId: string }>} charge
 * @property {(paymentId: string, amount: number) => Promise<{ refundId: string }>} refund
 */
export {}
