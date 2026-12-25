/** 金流的替身：介面照 src/payments/gateway.js */
export function fakeGateway({ chargeError } = {}) {
  const calls = []
  return {
    calls,
    async charge(amount, orderId) {
      calls.push({ type: 'charge', amount, orderId })
      if (chargeError) throw chargeError
      return { paymentId: `P-${orderId}` }
    },
  }
}

export function fakeMailer({ error } = {}) {
  const sent = []
  return {
    sent,
    async send(mail) {
      if (error) throw error
      sent.push(mail)
    },
  }
}
