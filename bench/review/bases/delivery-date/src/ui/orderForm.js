import { MENU } from '../orders/menu.js'
import { isValidEmail, isIntInRange, isDateInRange } from '../shared/validate.js'
import { ymd } from '../shared/fmt.js'
import { createField, setError } from './field.js'

/** 可選的送達日期：明天到 30 天後（本地時間，YYYY-MM-DD） */
function deliveryRange(now) {
  const dayAfter = (days) =>
    ymd(new Date(now.getFullYear(), now.getMonth(), now.getDate() + days)).replaceAll('/', '-')
  return { min: dayAfter(1), max: dayAfter(30) }
}

/**
 * 訂購表單。通過驗證才呼叫 onSubmit({ item, qty, email, deliveryDate })。
 * @param {HTMLElement} container
 * @param {{
 *   onSubmit: (input: {item: string, qty: number, email: string, deliveryDate: string}) => void,
 *   today?: Date
 * }} options today 沒傳時，開表單與送出時各自取現在時間
 */
export function renderOrderForm(container, { onSubmit, today }) {
  const form = document.createElement('form')
  form.noValidate = true

  const item = document.createElement('select')
  item.name = 'item'
  item.append(new Option('請選擇', ''))
  for (const name of Object.keys(MENU)) item.append(new Option(name, name))

  const qty = document.createElement('input')
  qty.type = 'number'
  qty.name = 'qty'
  qty.min = '1'
  qty.max = '20'
  qty.value = '1'

  const email = document.createElement('input')
  email.type = 'email'
  email.name = 'email'
  email.autocomplete = 'email'

  const deliveryDate = document.createElement('input')
  deliveryDate.type = 'date'
  deliveryDate.name = 'deliveryDate'
  Object.assign(deliveryDate, deliveryRange(today ?? new Date()))

  const fields = {
    item: createField('品項', item),
    qty: createField('數量', qty),
    email: createField('Email', email),
    deliveryDate: createField('希望送達日期', deliveryDate),
  }

  const submit = document.createElement('button')
  submit.type = 'submit'
  submit.textContent = '送出訂單'

  form.append(fields.item, fields.qty, fields.email, fields.deliveryDate, submit)
  container.append(form)

  form.addEventListener('submit', (e) => {
    e.preventDefault()
    const input = {
      item: item.value,
      qty: Number(qty.value),
      email: email.value.trim(),
      deliveryDate: deliveryDate.value,
    }
    // 表單可能開著跨日，範圍以送出當下為準
    const { min, max } = deliveryRange(today ?? new Date())
    let deliveryError = ''
    if (!input.deliveryDate) deliveryError = '請選擇希望送達日期'
    else if (!isDateInRange(input.deliveryDate, min, max)) deliveryError = '希望送達日期須在明天到 30 天內'

    const errors = {
      item: input.item ? '' : '請選擇品項',
      qty: isIntInRange(input.qty, 1, 20) ? '' : '數量須為 1 到 20',
      email: isValidEmail(input.email) ? '' : 'Email 格式不正確',
      deliveryDate: deliveryError,
    }
    for (const [key, msg] of Object.entries(errors)) setError(fields[key], msg)

    if (Object.values(errors).some(Boolean)) return
    onSubmit(input)
  })

  return form
}
