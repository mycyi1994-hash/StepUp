// 주소 확인 전용. 웹 지갑, 로그인, 외부 이동, 잔액 및 자산 처리 모듈을 가져오지 않는다.
const endpoint = 'https://stepup-attester.gana003.workers.dev/v2/profile/link'

export function profileRequest(search) {
  const match = /^\?l=([a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})\.([a-f0-9]{32})$/.exec(search)
  return match ? { user: match[1], nonce: match[2] } : null
}

export function profileMessage(user, nonce) {
  return 'STEPUP iOS · 계정 주소 확인\n계정: ' + user + '\n확인 번호: ' + nonce + '\n'
}

export async function verifyProfile({ user, nonce }, provider, send = fetch) {
  const [address] = await provider.request({ method: 'eth_requestAccounts' })
  if (!/^0x[0-9a-f]{40}$/i.test(address)) throw new Error('address')
  const bytes = new TextEncoder().encode(profileMessage(user, nonce))
  const hex = '0x' + Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('')
  const signature = await provider.request({ method: 'personal_sign', params: [hex, address] })
  if (!/^0x[0-9a-f]+$/i.test(signature)) throw new Error('signature')
  const res = await send(endpoint, {
    method: 'POST', credentials: 'omit', redirect: 'error', referrerPolicy: 'no-referrer',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ user, nonce, address, signature }),
  })
  if (!res.ok || (await res.json())?.ok !== true) throw new Error('unconfirmed')
}

function start() {
  const request = location.hash ? null : profileRequest(location.search)
  history.replaceState(null, '', location.pathname)
  const en = !navigator.language.toLowerCase().startsWith('ko')
  const button = document.getElementById('confirm')
  const status = document.getElementById('status')
  if (en) {
    document.documentElement.lang = 'en'
    document.title = 'StepUp · Verify wallet address'
    document.getElementById('title').textContent = 'Verify wallet address'
    document.getElementById('scope').textContent = 'Sign a message to confirm your public address. There is no fee. This does not move assets or set a web payout address.'
    document.getElementById('gift').textContent = 'Your first link gives you 10 premium draws. The draws and resulting shoes stay on your account and cannot be transferred or cashed out. Previous links are not rewarded again.'
    document.getElementById('notice').textContent = 'Only sign if you started this request in StepUp. It expires in 10 minutes and can be used once.'
    button.textContent = 'Link wallet'
    status.textContent = 'Start verification from the StepUp app.'
  }
  if (!request) return
  function ready() {
    const provider = window.ethereum || window.okxwallet
    if (!provider?.request || !button.hidden || button.disabled) return
    status.textContent = ''
    button.hidden = false
  }
  ready()
  if (button.hidden) {
    status.textContent = en ? 'Open from StepUp in MetaMask or OKX Wallet.' : 'StepUp에서 MetaMask 또는 OKX Wallet으로 열어 주세요.'
    // 외부 앱에 따라 공급자가 페이지보다 늦게 준비될 수 있다. 클릭 전에는 어떤 요청도 보내지 않는다.
    window.addEventListener('ethereum#initialized', ready, { once: true })
    window.addEventListener('load', ready, { once: true })
    window.setTimeout(ready, 1500)
  }
  button.addEventListener('click', async () => {
    const provider = window.ethereum || window.okxwallet
    button.disabled = true
    status.textContent = en ? 'Confirm the message in your wallet.' : '지갑에서 확인 문장에 서명해 주세요.'
    try {
      await verifyProfile(request, provider)
      status.textContent = en ? 'Address verified. Return to StepUp to check the result.' : '주소를 확인했어요. StepUp 앱으로 돌아와 연결 결과를 확인하세요.'
    } catch {
      status.textContent = en ? 'Could not confirm. Check your status in StepUp and start a new request if needed.' : '확인을 마치지 못했어요. StepUp에서 연결 상태를 확인하고 필요하면 다시 요청해 주세요.'
    }
    button.hidden = true
  }, { once: true })
}

if (typeof document !== 'undefined') start()
