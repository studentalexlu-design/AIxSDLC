import { MENU } from '../orders/menu.js'
import { isValidEmail, isIntInRange } from '../shared/validate.js'
import { createField, setError } from './field.js'

/**
 * 訂購表單。通過驗證才呼叫 onSubmit({ item, qty, email })。
 * @param {HTMLElement} container
 * @param {{ onSubmit: (input: {item: string, qty: number, email: string}) => void }} options
 */
export function renderOrderForm(container, { onSubmit }) {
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

  const fields = {
    item: createField('品項', item),
    qty: createField('數量', qty),
    email: createField('Email', email),
  }

  const submit = document.createElement('button')
  submit.type = 'submit'
  submit.textContent = '送出訂單'

  form.append(fields.item, fields.qty, fields.email, submit)
  container.append(form)

  form.addEventListener('submit', (e) => {
    e.preventDefault()
    const input = { item: item.value, qty: Number(qty.value), email: email.value.trim() }

    const errors = {
      item: input.item ? '' : '請選擇品項',
      qty: isIntInRange(input.qty, 1, 20) ? '' : '數量須為 1 到 20',
      email: isValidEmail(input.email) ? '' : 'Email 格式不正確',
    }
    for (const [key, msg] of Object.entries(errors)) setError(fields[key], msg)

    if (Object.values(errors).some(Boolean)) return
    onSubmit(input)
  })

  return form
}
