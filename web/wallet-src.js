import {
  createPublicClient, createWalletClient, custom, defineChain, getAddress, http,
  parseAbi, parseAbiItem, parseSignature, stringToHex,
} from 'viem'
import { createEVMClient } from '@metamask/connect-evm'
import { readLaunch, startLogin, clearLogin, finishLogin } from './wallet-login.js'
import { SHOE_NAMES_KO } from './shoe-catalog.js'
import {
  accountRef, blockRanges, createApi, formatSup, jwtClaims, linkRequestFromSearch, opStatusLabel, parseSup, recentTotp, sameWallet,
  sneakerContractFor, sneakerContracts, walletLinkMessage,
} from './wallet-core.js'

// STEPUP 지갑 페이지 — 지갑 연결 · 보너스 뽑기 · 꺼내기 · 넣기.
//
// 금액 · 신발 · 한도는 서버가 정하고, 서명과 가스비는 어테스터 워커가 맡는다.
// 이 페이지가 "완료"라고 말하는 것은 서버가 체인에서 확정을 본 뒤(CONFIRMED) 뿐이다.

const config = window.STEPUP_WALLET_CONFIG || {}
const chain = defineChain({
  id: Number(config.chainId || 91342),
  name: Number(config.chainId) === 9134 ? 'GIWA' : 'GIWA Sepolia',
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [config.rpcUrl || 'https://sepolia-rpc.giwa.io'] } },
  blockExplorers: { default: { name: 'GIWA Explorer', url: config.explorer || 'https://sepolia-explorer.giwa.io' } },
})
const configured = Boolean(config.supabaseUrl && config.supabaseKey && config.attesterUrl && config.sneakers && config.vault && config.sup)
const publicClient = createPublicClient({ chain, transport: http(chain.rpcUrls.default.http[0]) })

const supAbi = parseAbi([
  'function name() view returns (string)',
  'function nonces(address) view returns (uint256)',
  'function balanceOf(address) view returns (uint256)',
])
const vaultAbi = parseAbi([
  'function minDeposit() view returns (uint256)',
  'function depositWithPermit(uint256 amount, bytes32 account, uint256 deadline, uint8 v, bytes32 r, bytes32 s)',
])
const sneakersAbi = parseAbi([
  'function ownerOf(uint256) view returns (address)',
  'function deposit(uint256 tokenId, bytes32 account)',
])
const RARITY_KO = { COMMON: '일반', RARE: '레어', EPIC: '희귀', LEGENDARY: '레전더리' }
const transferEvent = parseAbiItem('event Transfer(address indexed from, address indexed to, uint256 indexed tokenId)')

// 로그인 세션은 메모리에만 둔다. 인증 주소는 비동기 요청을 시작하기 전에 지운다.
let token = null
const setToken = t => { token = t }
const api = createApi(config, () => token)
const linkRequest = linkRequestFromSearch(location.search)
let initialHash = location.hash
const callback = new URLSearchParams(location.search)
if (location.search || location.hash) history.replaceState(null, '', location.pathname)
try { sessionStorage.removeItem('stepup.wallet.token') } catch {}
window.addEventListener('pagehide', () => { token = null })
window.addEventListener('pageshow', e => { if (e.persisted) location.reload() })

// ── 화면 ──
const app = document.querySelector('#app')
const status = document.querySelector('#status')
function say(text) { status.textContent = text || '' }
function el(tag, attrs = {}, ...children) {
  const node = document.createElement(tag)
  for (const [k, v] of Object.entries(attrs)) {
    if (k === 'onclick') node.addEventListener('click', v)
    else if (v !== undefined && v !== null && v !== false) node.setAttribute(k, v === true ? '' : v)
  }
  for (const c of children.flat()) if (c !== null && c !== undefined && c !== false) node.append(c)
  return node
}
function card(title, ...children) { return el('section', { class: 'card' }, el('h2', {}, title), ...children) }
function explorerTx(hash) {
  return el('a', { href: `${chain.blockExplorers.default.url}/tx/${hash}`, target: '_blank', rel: 'noopener' }, '거래 보기')
}
async function guard(button, work) {
  const buttons = [...document.querySelectorAll('button')]
  buttons.forEach((b) => { b.disabled = true })
  try {
    await work()
  } catch (e) {
    // 로그인이 만료됐거나 2단계 인증이 오래됐으면 그 단계로 돌아간다(오류 문구만 남기지 않는다)
    if (e?.status === 401) {
      setToken(null)
      renderLogin()
      say('로그인이 만료되었습니다. 다시 로그인해 주세요.')
    } else if (/2단계 인증이 필요/.test(e?.message ?? '')) {
      await renderMfa().catch(() => {})
      say('안전을 위해 2단계 인증을 다시 해 주세요.')
    } else {
      say(e?.shortMessage || e?.message || '잠시 뒤에 다시 해 주세요')
    }
  } finally {
    buttons.forEach((b) => { b.disabled = false })
  }
}

// ── 지갑 ──
let evmClientPromise
async function connectWallet() {
  let provider
  let accounts
  if (window.ethereum) {
    provider = window.ethereum
    accounts = await provider.request({ method: 'eth_requestAccounts' })
  } else {
    evmClientPromise ??= createEVMClient({
      dapp: { name: 'STEPUP', url: location.origin, iconUrl: new URL('assets/favicon.svg', location.href).href },
      api: { supportedNetworks: { [`0x${chain.id.toString(16)}`]: chain.rpcUrls.default.http[0] } },
    })
    const evm = await evmClientPromise
    ;({ accounts } = await evm.connect({ chainIds: [`0x${chain.id.toString(16)}`] }))
    provider = evm.getProvider()
  }
  await ensureChain(provider)
  const account = getAddress(accounts[0])
  return { provider, account, wallet: createWalletClient({ account, chain, transport: custom(provider) }) }
}

async function ensureChain(provider) {
  const hexId = `0x${chain.id.toString(16)}`
  if (Number(await provider.request({ method: 'eth_chainId' })) === chain.id) return
  try {
    await provider.request({ method: 'wallet_switchEthereumChain', params: [{ chainId: hexId }] })
  } catch (error) {
    if (error?.code !== 4902) throw error
    await provider.request({
      method: 'wallet_addEthereumChain',
      params: [{
        chainId: hexId, chainName: chain.name, nativeCurrency: chain.nativeCurrency,
        rpcUrls: chain.rpcUrls.default.http, blockExplorerUrls: [chain.blockExplorers.default.url],
      }],
    })
  }
}

// ── 단계 1: 로그인 ──
function renderLogin(launch = null) {
  app.replaceChildren(card('로그인',
    el('p', {}, 'STEPUP 앱과 같은 구글 계정으로 로그인해 주세요.'),
    el('button', { class: 'primary', onclick: e => guard(e.target, async () => {
      location.assign(await startLogin(config, location.origin + location.pathname, launch, sessionStorage))
    }) }, '구글로 로그인'),
  ))
}

async function begin() {
  if (linkRequest || !configured) {
    initialHash = ''
    return main()
  }
  try {
    if (callback.has('error')) throw new Error()
    if (callback.has('code')) {
      if (initialHash || callback.getAll('code').length !== 1) throw new Error()
      const code = callback.get('code')
      callback.delete('code')
      token = await finishLogin(config, code, sessionStorage)
    } else {
      clearLogin(sessionStorage)
      const launch = readLaunch(initialHash)
      initialHash = ''
      if (launch) {
        renderLogin(launch)
        return
      }
    }
  } catch {
    initialHash = ''
    try { clearLogin(sessionStorage) } catch {}
    setToken(null)
    app.replaceChildren(card('로그인을 확인하지 못했습니다', el('p', {}, '로그인이 취소됐거나 앱과 계정이 다를 수 있습니다. 앱에서 지갑을 다시 열고 5분 안에 같은 구글 계정으로 로그인해 주세요.')))
    return
  }
  await main()
}

// ── 단계 2: 2단계 인증 ──
async function renderMfa() {
  const user = await api.user()
  const factor = (user.factors || []).find((f) => f.factor_type === 'totp' && f.status === 'verified')
  const code = el('input', { inputmode: 'numeric', autocomplete: 'one-time-code', maxlength: 6, placeholder: '6자리 번호' })
  let factorId = factor?.id
  const children = []
  if (!factor) {
    for (const f of user.factors || []) {
      if (f.factor_type === 'totp' && f.status !== 'verified') await api.unenroll(f.id).catch(() => {})
    }
    const enrolled = await api.enrollTotp()
    factorId = enrolled.id
    children.push(
      el('p', {}, '지갑을 연결하고 꺼내려면 2단계 인증이 필요합니다. Google Authenticator 같은 인증 앱으로 아래 QR 을 찍어 주세요.'),
      el('img', { class: 'qr', src: enrolled.totp.qr_code, alt: '2단계 인증 QR' }),
      el('p', { class: 'mono' }, `직접 입력: ${enrolled.totp.secret}`),
    )
  } else {
    children.push(el('p', {}, '인증 앱에 나온 6자리 번호를 넣어 주세요.'))
  }
  children.push(code, el('button', {
    class: 'primary',
    onclick: (e) => guard(e.target, async () => {
      const ch = await api.challenge(factorId)
      const session = await api.verify(factorId, ch.id, code.value.trim())
      if (!session.access_token || jwtClaims(session.access_token)?.sub !== user.id) {
        throw Object.assign(new Error(), { status: 401 })
      }
      setToken(session.access_token)
      say('2단계 인증을 마쳤습니다.')
      await main()
    }),
  }, '확인'))
  app.replaceChildren(card('2단계 인증', ...children))
}

// ── 작업 따라가기 — 체인에서 확정될 때까지 ──
async function runOp(opId, label) {
  say(`${label}: 서명하고 체인에 보내는 중…`)
  const sent = await api.attester(`/v2/ops/${opId}/execute`)
  say(`${label}: 체인에 보냈습니다. 확정을 기다리는 중…`)
  const deadline = Date.now() + 5 * 60 * 1000
  while (Date.now() < deadline) {
    await new Promise((r) => setTimeout(r, 4000))
    // 잠깐 연결이 끊겨도 따라가기를 멈추지 않는다(로그인 만료는 guard 가 처리한다)
    let op
    try {
      ;[op] = await api.select(`chain_ops?id=eq.${opId}&select=status,tx_hash`)
    } catch (e) {
      if (e?.status === 401) throw e
      continue
    }
    if (op?.status === 'CONFIRMED') {
      say(`${label}: 완료 (체인에서 확정)`)
      return main()
    }
    if (op?.status === 'EXPIRED') {
      say(`${label}: 체인에 올라가지 않아 되돌렸습니다.`)
      return main()
    }
  }
  say(`${label}: 아직 확정되지 않았습니다. 잠시 뒤 다시 열면 결과가 보입니다. (${sent.tx})`)
  return main()
}

// ── 단계 3~: 지갑 · 꺼내기 · 넣기 ──
async function renderWallet(userId) {
  const [me, [econ], [wallet], shoes, ops] = await Promise.all([
    api.user(),
    api.rpc('my_economy'),
    api.rpc('my_wallet'),
    api.rpc('my_sneakers'),
    api.select('chain_ops?select=id,kind,status,amount,tx_hash,deadline,created_at&order=created_at.desc&limit=8'),
  ])
  const sections = []

  if (wallet?.paused) {
    sections.push(card('잠시 멈춤', el('p', {}, '안전 점검으로 체인 작업을 잠시 멈췄습니다. 잔고와 신발은 그대로 안전합니다.')))
  }

  if (!wallet?.address) {
    sections.push(card('지갑 연결',
      // 어느 계정에 연결되는지 서명 전에 보여 준다 — 남이 보낸 링크로 열렸으면 여기서 알아채야 한다
      // (한 번 연결한 지갑은 그 계정에 묶인다)
      el('p', {}, `연결할 STEPUP 계정: ${me?.email || '(이메일 없음)'}`),
      el('p', {}, '지갑을 연결하면 보너스 뽑기 10회(첫 번째는 Genesis 확정)를 드립니다. 한 지갑은 한 계정에만 연결됩니다. 내 계정이 아니면 연결하지 마세요.'),
      el('button', {
        class: 'primary',
        onclick: (e) => guard(e.target, async () => {
          const { provider, account } = await connectWallet()
          const message = await api.rpc('wallet_link_challenge')
          const nonce = String(message).match(/확인 번호: ([0-9a-f]+)/)?.[1]
          say('지갑 앱에서 서명해 주세요. 거래가 아니며 수수료가 들지 않습니다.')
          const signature = await provider.request({ method: 'personal_sign', params: [stringToHex(message), account] })
          await api.attester('/v2/wallet/link', { address: account, nonce, signature })
          say('지갑을 연결했습니다.')
          await main()
        }),
      }, '지갑 연결하기'),
    ))
    app.replaceChildren(...sections)
    return
  }

  const openAt = wallet.withdraw_open_at ? new Date(wallet.withdraw_open_at) : null
  sections.push(card('내 지갑',
    // 어느 계정으로 열렸는지 보여 준다 — 남이 보낸 링크로 열렸으면 여기서 알아챈다
    el('p', {}, `STEPUP 계정 ${me?.email || '(이메일 없음)'}`),
    el('p', { class: 'mono' }, wallet.address),
    el('p', {}, `앱 잔고 ${formatSup(econ?.balance)} SUP · 오늘 꺼낸 양 ${formatSup(wallet.withdrawn_today)} / ${formatSup(wallet.withdraw_daily_limit)} SUP`),
    openAt && openAt > new Date() ? el('p', { class: 'note' }, `보안을 위해 ${openAt.toLocaleString('ko-KR')} 부터 꺼낼 수 있습니다.`) : null,
  ))

  if (wallet.bonus_left > 0) {
    sections.push(card('보너스 뽑기',
      el('p', {}, `${wallet.bonus_left}회 남았습니다.${wallet.genesis_left > 0 ? ' 이번 뽑기는 Genesis(희귀 이상) 확정입니다.' : ''} 뽑은 신발은 지갑으로 발행되고, 앱에서 50km 를 달리기 전까지는 옮길 수 없습니다.`),
      el('button', {
        class: 'primary',
        onclick: (e) => guard(e.target, async () => runOp(await api.rpc('bonus_draw_request'), '보너스 뽑기')),
      }, '보너스 뽑기'),
    ))
  }

  const amount = el('input', { inputmode: 'decimal', placeholder: '꺼낼 SUP' })
  const withdrawable = (shoes || []).filter((s) => s.can_withdraw)
  sections.push(card('지갑으로 꺼내기',
    el('p', {}, '가스비는 STEPUP 이 냅니다.'),
    el('div', { class: 'row' }, amount, el('button', {
      class: 'secondary',
      onclick: (e) => guard(e.target, async () => {
        const v = parseSup(amount.value)
        if (!v) throw new Error('금액을 확인해 주세요')
        await runOp(await api.rpc('sup_withdraw_request', { p_amount: v.text }), 'SUP 꺼내기')
      }),
    }, 'SUP 꺼내기')),
    withdrawable.length
      ? el('ul', { class: 'list' }, withdrawable.map((s) => el('li', {},
          // 새 도감(0045) 신발은 이름 · 그림까지 — 어느 신발을 꺼내는지 보이게
          SHOE_NAMES_KO[s.model_id]
            ? el('img', { class: 'shoe', src: `assets/sneakers/shoe_${Number(s.model_id)}.webp`, alt: '', width: 44, height: 44 })
            : null,
          el('span', {}, `${SHOE_NAMES_KO[s.model_id] ? `${SHOE_NAMES_KO[s.model_id]} · ` : ''}${RARITY_KO[s.rarity] ?? s.rarity} Lv${s.level}${Number.isFinite(s.efficiency_bps) ? ` · 효율성 +${(s.efficiency_bps / 100).toFixed(1)}%` : ''} · 내구도 ${Math.round(s.durability)}${s.genesis_no ? ` · Genesis #${s.genesis_no}` : ''}`),
          el('button', {
            class: 'secondary small',
            onclick: (e) => guard(e.target, async () => runOp(await api.rpc('sneaker_withdraw_request', { p_sneaker_id: s.id }), '신발 꺼내기')),
          }, '꺼내기'))))
      : el('p', { class: 'note' }, '꺼낼 수 있는 신발이 없습니다. 무료로 받은 신발은 50km 를 달린 뒤 꺼낼 수 있습니다.'),
  ))

  const depositAmount = el('input', { inputmode: 'decimal', placeholder: '넣을 SUP' })
  const walletShoes = el('ul', { class: 'list' })
  sections.push(card('앱으로 넣기',
    el('p', {}, '넣기는 지갑에서 직접 보내는 거래입니다. 체인에서 확정된 뒤 앱에 반영됩니다.'),
    el('div', { class: 'row' }, depositAmount, el('button', {
      class: 'secondary',
      onclick: (e) => guard(e.target, async () => {
        const v = parseSup(depositAmount.value)
        if (!v) throw new Error('금액을 확인해 주세요')
        const min = await publicClient.readContract({ address: config.vault, abi: vaultAbi, functionName: 'minDeposit' })
        if (v.wei < min) throw new Error(`${formatSup(Number(min) / 1e18)} SUP 이상부터 넣을 수 있습니다`)
        const { account, wallet: w } = await connectWallet()
        if (!sameWallet(account, wallet.address)) {
          throw new Error(`이 계정에 연결된 지갑(${wallet.address.slice(0, 6)}…${wallet.address.slice(-4)})으로 바꿔 주세요`)
        }
        const deadline = BigInt(Math.floor(Date.now() / 1000) + 1800)
        const [name, nonce] = await Promise.all([
          publicClient.readContract({ address: config.sup, abi: supAbi, functionName: 'name' }),
          publicClient.readContract({ address: config.sup, abi: supAbi, functionName: 'nonces', args: [account] }),
        ])
        say('지갑 앱에서 SUP 사용을 허락해 주세요.')
        const sig = await w.signTypedData({
          domain: { name, version: '1', chainId: chain.id, verifyingContract: config.sup },
          types: { Permit: [
            { name: 'owner', type: 'address' }, { name: 'spender', type: 'address' }, { name: 'value', type: 'uint256' },
            { name: 'nonce', type: 'uint256' }, { name: 'deadline', type: 'uint256' },
          ] },
          primaryType: 'Permit',
          message: { owner: account, spender: config.vault, value: v.wei, nonce, deadline },
        })
        // 지갑마다 v 를 0/1 또는 27/28 로 준다 — viem 이 맞춰 준다
        const { r, s, v: sv, yParity } = parseSignature(sig)
        const vv = sv != null ? Number(sv) : 27 + yParity
        say('지갑 앱에서 넣기 거래를 보내 주세요.')
        const hash = await w.writeContract({
          address: config.vault, abi: vaultAbi, functionName: 'depositWithPermit',
          args: [v.wei, accountRef(userId), deadline, vv, r, s],
        })
        say('보냈습니다. 체인에서 확정되면 앱 잔고에 들어갑니다.')
        status.append(' ', explorerTx(hash))
      }),
    }, 'SUP 넣기')),
    el('button', {
      class: 'secondary',
      onclick: (e) => guard(e.target, async () => {
        const { account, wallet: w } = await connectWallet()
        if (!sameWallet(account, wallet.address)) {
          throw new Error(`이 계정에 연결된 지갑(${wallet.address.slice(0, 6)}…${wallet.address.slice(-4)})으로 바꿔 주세요`)
        }
        say('지갑의 신발을 찾는 중…')
        // 이 계정이 꺼낸 신발은 서버가 번호를 안다. 체인에서 산 신발은 받은 기록(Transfer)을 찾는다 —
        // RPC 가 한 번에 10,000 블록까지만 읽으므로 나눠서, 몇 개씩 함께 읽는다.
        // 컨트랙트는 둘이다: v2(지갑으로 처음 꺼낸 신발) · v3(앱에서 뽑아 금고로 발행된 신발을 꺼낸 것)
        const ids = new Set((shoes || []).filter((x) => x.chain_state === 'ON_CHAIN' && x.token_id != null)
          .map((x) => BigInt(x.token_id)))
        const head = await publicClient.getBlockNumber()
        const ranges = sneakerContracts(config).flatMap(([address, from]) =>
          blockRanges(from, head).map((r) => [address, ...r]))
        for (let i = 0; i < ranges.length; i += 4) {
          say(`지갑의 신발을 찾는 중… ${Math.min(100, Math.round((i / ranges.length) * 100))}%`)
          const pages = await Promise.all(ranges.slice(i, i + 4).map(([address, fromBlock, toBlock]) =>
            publicClient.getLogs({ address, event: transferEvent, args: { to: account }, fromBlock, toBlock })))
          for (const log of pages.flat()) ids.add(log.args.tokenId)
        }
        const owned = []
        for (const id of ids) {
          const address = sneakerContractFor(id, config)
          if (!address) continue
          const owner = await publicClient.readContract({ address, abi: sneakersAbi, functionName: 'ownerOf', args: [id] })
            .catch(() => null)
          if (owner && getAddress(owner) === account) owned.push(id)
        }
        walletShoes.replaceChildren(...(owned.length ? owned.map((id) => el('li', {},
          el('span', {}, `신발 #${id}`),
          el('button', {
            class: 'secondary small',
            onclick: (ev) => guard(ev.target, async () => {
              say('지갑 앱에서 넣기 거래를 보내 주세요.')
              const hash = await w.writeContract({
                address: sneakerContractFor(id, config), abi: sneakersAbi, functionName: 'deposit', args: [id, accountRef(userId)],
              })
              say('보냈습니다. 체인에서 확정되면 앱 신발장에 들어갑니다.')
              status.append(' ', explorerTx(hash))
            }),
          }, '앱으로 넣기'))) : [el('li', {}, '지갑에 STEPUP 신발이 없습니다.')]))
        say('')
      }),
    }, '지갑의 신발 불러오기'),
    walletShoes,
  ))

  if (ops?.length) {
    const KIND = { SUP_WITHDRAW: 'SUP 꺼내기', SNEAKER_WITHDRAW: '신발 꺼내기', BONUS_MINT: '보너스 뽑기' }
    sections.push(card('최근 작업', el('ul', { class: 'list' }, ops.map((o) => {
      const label = KIND[o.kind] ?? o.kind
      // 예약만 되고 체인에 못 보낸 작업(연결이 끊겼을 때)은 유효 시간 안이면 다시 보낼 수 있다.
      // 같은 작업 번호라 체인은 한 번만 받는다.
      const resumable = (o.status === 'RESERVED' || o.status === 'SIGNED') && !o.tx_hash && new Date(o.deadline) > new Date()
      return el('li', {},
        el('span', {}, `${label}${o.amount ? ` ${formatSup(o.amount)} SUP` : ''} — ${opStatusLabel(o.status)}`),
        o.tx_hash ? explorerTx(o.tx_hash) : null,
        resumable
          ? el('button', { class: 'secondary small', onclick: (e) => guard(e.target, () => runOp(o.id, label)) }, '다시 보내기')
          : null)
    }))))
  }

  app.replaceChildren(...sections)
}

// ── 지갑 앱 브라우저의 연결 요청 — 로그인 · 2단계 인증 없이, 서명 한 번 ──
function renderLinkRequest(request) {
  const done = () => app.replaceChildren(card('연결했어요',
    el('p', {}, '지갑을 STEPUP 계정에 연결했어요. STEPUP 앱으로 돌아가 주세요 — 앱이 연결을 확인해요.'),
  ))
  app.replaceChildren(card('지갑 연결',
    el('p', {}, 'STEPUP 앱에서 보낸 연결 요청이에요. 아래 버튼을 누르고 지갑에서 서명하면 연결돼요. 거래가 아니라 수수료가 들지 않아요.'),
    el('p', { class: 'note' }, '한 지갑은 한 STEPUP 계정에만 연결돼요. 내가 앱에서 누른 요청이 아니면 연결하지 마세요. 요청은 10분 동안만 쓸 수 있어요.'),
    el('button', {
      class: 'primary',
      onclick: (e) => guard(e.target, async () => {
        // 지갑 앱 안의 브라우저에는 지갑이 들어 있다(window.ethereum). 서명만 하므로 네트워크를 바꾸지 않는다
        if (!window.ethereum) {
          say('지갑 앱(MetaMask · OKX) 안의 브라우저에서 열어 주세요.')
          return
        }
        const accounts = await window.ethereum.request({ method: 'eth_requestAccounts' })
        const account = getAddress(accounts[0])
        const message = walletLinkMessage(request.user, request.nonce)
        say('지갑에서 서명해 주세요. 거래가 아니며 수수료가 들지 않습니다.')
        const signature = await window.ethereum.request({ method: 'personal_sign', params: [stringToHex(message), account] })
        await api.attesterOpen('/v2/wallet/link-request', { user: request.user, nonce: request.nonce, address: account, signature })
        say('')
        done()
      }),
    }, '지갑 연결하기'),
  ))
}

async function main() {
  if (linkRequest) {
    if (!config.attesterUrl) {
      app.replaceChildren(card('준비 중', el('p', {}, 'GIWA 연결을 준비하고 있습니다.')))
      return
    }
    renderLinkRequest(linkRequest)
    return
  }
  if (!configured) {
    app.replaceChildren(card('준비 중', el('p', {}, 'GIWA 연결을 준비하고 있습니다.')))
    return
  }
  const claims = token ? jwtClaims(token) : null
  if (!claims || claims.exp * 1000 < Date.now() + 30_000) {
    setToken(null)
    renderLogin()
    return
  }
  try {
    // 로그인이 aal2 여도 인증을 한 지 오래됐으면 다시 묻는다(서버도 15분 안의 인증만 인정한다)
    if (!recentTotp(claims)) {
      await renderMfa()
      return
    }
    await renderWallet(claims.sub)
  } catch (e) {
    if (e?.status === 401) {
      setToken(null)
      renderLogin()
      say('로그인이 만료되었습니다. 다시 로그인해 주세요.')
      return
    }
    say(e?.message || '잠시 뒤에 다시 해 주세요')
  }
}

begin()
