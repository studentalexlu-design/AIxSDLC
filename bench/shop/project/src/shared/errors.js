export class ValidationError extends Error {
  constructor(field, message) {
    super(message)
    this.name = 'ValidationError'
    this.field = field
  }
}

export class NotFoundError extends Error {
  constructor(what, id) {
    super(`找不到${what}：${id}`)
    this.name = 'NotFoundError'
    this.id = id
  }
}

/** 金流那一端失敗。原始錯誤放在 cause，不給使用者看。 */
export class PaymentError extends Error {
  constructor(message, options) {
    super(message, options)
    this.name = 'PaymentError'
  }
}
