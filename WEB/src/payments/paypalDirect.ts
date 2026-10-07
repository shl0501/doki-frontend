/**
 * 해외 결제: 포트원을 거치지 않고 PayPal JS SDK 버튼을 그린다.
 *
 * 주문(금액·통화)은 서버가 PayPal 에 이미 만들어 두었다(`paypal_order_id`). 버튼은 그
 * 주문을 구매자에게 승인받기만 하고, 돈은 승인 뒤 서버 complete 가 capture 할 때 빠진다.
 * 그래서 여기서는 금액을 다루지 않는다.
 */

interface PayPalButtonsInstance {
  render: (selector: string | HTMLElement) => Promise<void>
  close?: () => Promise<void>
}

interface PayPalNamespace {
  Buttons: (options: {
    style?: Record<string, unknown>
    createOrder: () => Promise<string> | string
    onApprove: () => Promise<void> | void
    onCancel?: () => void
    onError?: (error: unknown) => void
  }) => PayPalButtonsInstance
}

declare global {
  interface Window {
    paypal?: PayPalNamespace
  }
}

const SCRIPT_ID = 'paypal-js-sdk'
let loading: { key: string; promise: Promise<PayPalNamespace> } | null = null

/** 같은 client-id·통화면 SDK 를 한 번만 불러온다. 통화가 바뀌면 다시 불러온다. */
function loadSdk(clientId: string, currency: string): Promise<PayPalNamespace> {
  const key = `${clientId}:${currency}`
  if (loading?.key === key) return loading.promise
  document.getElementById(SCRIPT_ID)?.remove()
  delete window.paypal
  const promise = new Promise<PayPalNamespace>((resolve, reject) => {
    const script = document.createElement('script')
    script.id = SCRIPT_ID
    script.src =
      'https://www.paypal.com/sdk/js?' +
      new URLSearchParams({ 'client-id': clientId, currency, intent: 'capture', components: 'buttons' }).toString()
    script.async = true
    script.onload = () => (window.paypal ? resolve(window.paypal) : reject(new Error('PayPal SDK did not load.')))
    script.onerror = () => {
      loading = null
      reject(new Error('PayPal SDK did not load.'))
    }
    document.head.appendChild(script)
  })
  loading = { key, promise }
  return promise
}

export interface PayPalDirectCallbacks {
  onApprove: () => void
  onCancel: () => void
  onError: (error: Error) => void
}

export async function renderPayPalDirectButtons(
  container: string,
  { clientId, orderId, currency }: { clientId: string; orderId: string; currency: string },
  callbacks: PayPalDirectCallbacks,
): Promise<void> {
  const paypal = await loadSdk(clientId, currency)
  const target = document.querySelector<HTMLElement>(container)
  if (target) target.innerHTML = ''
  await paypal
    .Buttons({
      style: { layout: 'vertical', shape: 'rect', label: 'paypal' },
      createOrder: () => orderId,
      onApprove: () => callbacks.onApprove(),
      onCancel: () => callbacks.onCancel(),
      onError: (error) => callbacks.onError(error instanceof Error ? error : new Error('PayPal payment failed.')),
    })
    .render(container)
}
