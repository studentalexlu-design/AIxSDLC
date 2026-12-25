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
