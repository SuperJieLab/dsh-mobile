window.__ModuleLoader__.load({
  id: 'dsh-mobile-gateway',
  factory(require) {
    const React = require('react')
    const h = React.createElement
    const PANEL_ID = 'dsh-mobile'
    const NS = 'dsh-mobile'
    const STATUS_PATH = '/dsh-mobile/status'
    const REFRESH_MS = 2000

    const ZH = {
      'page.title': 'DSH Mobile',
      'page.subtitle': '本机网关的监听状态',
      'nav.label': 'DSH Mobile',
      'state.unconfigured': '尚未配置监听地址',
      'state.listening': '正在监听',
      'state.retrying': '等待地址可用，正在重试',
      'state.failed': '监听失败',
      'state.unknown': '未知状态：{state}',
      'field.host': '监听地址',
      'field.port': '端口',
      'field.url': '给 App 的地址',
      'field.appUrls': '给 App 的候选地址',
      'field.attempts': '已尝试',
      'attempts.value': '{count} 次',
      'field.message': '原因',
      'field.code': '错误码',
      'field.stage': '阶段',
      'host.wildcard': '全部网卡（0.0.0.0）',
      'host.wildcard.warning': '全部网卡：同一局域网内的设备都能访问这个端口。给 App 的地址请从下面选。',
      'unconfigured.note': '没有显式 host，网关未在监听。请设置 host 后再启动。',
      'no.candidates': '没有可用的候选地址',
      'stage.runtime': '监听后的运行期错误',
      'stage.bind': '绑定阶段',
      'error.login': 'DSH 登录已失效，请刷新页面后重试。',
      'error.generic': '无法读取网关状态',
      'error.unknownVersion': '无法识别的状态响应',
      'error.refresh': '刷新失败：{message}',
      'loading': '正在等待网关的监听状态…',
      'button.refresh': '刷新',
      'button.refreshing': '刷新中…',
      'hint.poll': '每 2 秒自动刷新',
    }
    const EN = {
      'page.title': 'DSH Mobile',
      'page.subtitle': 'Listening status of this gateway',
      'nav.label': 'DSH Mobile',
      'state.unconfigured': 'No listening address configured',
      'state.listening': 'Listening',
      'state.retrying': 'Waiting for the address — retrying',
      'state.failed': 'Listener failed',
      'state.unknown': 'Unknown state: {state}',
      'field.host': 'Listen address',
      'field.port': 'Port',
      'field.url': 'App address',
      'field.appUrls': 'Candidate addresses for the app',
      'field.attempts': 'Attempts',
      'attempts.value': '{count} attempts',
      'field.message': 'Reason',
      'field.code': 'Error code',
      'field.stage': 'Stage',
      'host.wildcard': 'All interfaces (0.0.0.0)',
      'host.wildcard.warning': 'All interfaces: any device on the same local network can reach this port. Choose an address for the app from the list below.',
      'unconfigured.note': 'No host is configured, so the gateway is not listening. Set a host to start listening.',
      'no.candidates': 'No candidate addresses are available',
      'stage.runtime': 'Runtime error after listening',
      'stage.bind': 'Bind stage',
      'error.login': 'Your DSH session has expired. Refresh the page and try again.',
      'error.generic': 'Unable to read gateway status',
      'error.unknownVersion': 'Unrecognized status response',
      'error.refresh': 'Refresh failed: {message}',
      'loading': 'Waiting for the gateway listener status…',
      'button.refresh': 'Refresh',
      'button.refreshing': 'Refreshing…',
      'hint.poll': 'Refreshes every 2 seconds',
    }
    const STATE_KEY = {
      unconfigured: 'state.unconfigured',
      listening: 'state.listening',
      retrying: 'state.retrying',
      failed: 'state.failed',
    }
    const STATE_COLOR = {
      unconfigured: 'var(--dsw-alias-state-idle-primary)',
      listening: 'var(--dsw-alias-state-success-primary)',
      retrying: 'var(--dsw-alias-state-warn-primary)',
      failed: 'var(--dsw-alias-state-error-primary)',
    }
    const styles = {
      page: {
        boxSizing: 'border-box',
        maxWidth: '760px',
        minHeight: '100%',
        padding: '24px 28px 32px',
        color: 'var(--dsw-alias-label-primary)',
        background: 'var(--dsw-alias-bg-base)',
        fontFamily: 'inherit',
      },
      title: { margin: 0, fontSize: 22, fontWeight: 650, letterSpacing: '-0.01em' },
      subtitle: { margin: '4px 0 0', fontSize: 13, color: 'var(--dsw-alias-label-secondary)' },
      card: {
        margin: '16px 0',
        padding: '18px 20px',
        border: '1px solid var(--dsw-alias-border-l1)',
        borderRadius: 12,
        background: 'var(--dsw-alias-bg-layer-1)',
      },
      headingRow: { display: 'flex', alignItems: 'center', gap: 8 },
      dot: { width: 10, height: 10, borderRadius: '50%', flex: '0 0 auto' },
      stateTitle: { margin: 0, fontSize: 16, fontWeight: 600 },
      fields: { margin: '14px 0 0', display: 'grid', gap: 10 },
      field: {
        display: 'grid',
        gridTemplateColumns: 'minmax(88px, 120px) minmax(0, 1fr)',
        columnGap: 12,
        alignItems: 'baseline',
      },
      label: { margin: 0, fontSize: 13, color: 'var(--dsw-alias-label-secondary)' },
      value: { margin: 0, minWidth: 0, fontSize: 14, lineHeight: 1.5, overflowWrap: 'anywhere' },
      code: {
        padding: '2px 5px',
        border: '1px solid var(--dsw-alias-border-l1)',
        borderRadius: 6,
        background: 'var(--dsw-alias-bg-layer-2)',
        fontFamily: 'ui-monospace, SFMono-Regular, Menlo, monospace',
        fontSize: 13,
      },
      list: { margin: 0, paddingLeft: 18, display: 'grid', gap: 6 },
      note: { margin: '12px 0 0', fontSize: 13, lineHeight: 1.5, color: 'var(--dsw-alias-label-secondary)' },
      warning: { margin: '12px 0 0', fontSize: 13, lineHeight: 1.5, color: 'var(--dsw-alias-state-warn-primary)' },
      error: {
        margin: '16px 0',
        padding: '12px 14px',
        border: '1px solid var(--dsw-alias-state-error-primary)',
        borderRadius: 10,
        color: 'var(--dsw-alias-state-error-primary)',
        fontSize: 13,
        lineHeight: 1.5,
        overflowWrap: 'anywhere',
      },
      actions: { display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap' },
      button: {
        padding: '6px 14px',
        border: '1px solid var(--dsw-alias-border-l2)',
        borderRadius: 8,
        background: 'var(--dsw-alias-bg-layer-2)',
        color: 'var(--dsw-alias-label-primary)',
        font: 'inherit',
        cursor: 'pointer',
      },
      hint: { fontSize: 12, color: 'var(--dsw-alias-label-secondary)' },
    }

    function DshMobilePanelIcon(props) {
      const size = props && typeof props.size === 'number' ? props.size : 20
      const color = props && props.active ? 'var(--dsw-alias-brand-primary)' : 'currentColor'
      const line = {
        fill: 'none',
        stroke: color,
        strokeWidth: 1.8,
        strokeLinecap: 'round',
        strokeLinejoin: 'round',
      }
      return h('svg', {
        width: size,
        height: size,
        viewBox: '0 0 24 24',
        'aria-hidden': true,
        'data-dsh-mobile-icon': true,
        style: { display: 'block' },
      },
      h('rect', { x: 6, y: 2.5, width: 12, height: 19, rx: 2.5, ...line }),
      h('path', { d: 'M9.5 18.5h5', ...line }),
      h('path', { d: 'M9.5 6.5h5', ...line }))
    }

    function field(key, label, value) {
      return h('div', { key, style: styles.field },
        h('dt', { style: styles.label }, label),
        h('dd', { style: styles.value }, value))
    }

    function urls(list) {
      return h('ul', { style: styles.list },
        list.map(url => h('li', { key: url },
          h('code', { style: styles.code, 'data-dsh-mobile-url': url }, url))))
    }

    function StatusDetails(props) {
      const snapshot = props.snapshot
      const t = props.t
      const rows = []

      if (snapshot.state === 'unconfigured') {
        rows.push(field('port', t('field.port'), String(snapshot.port)))
        rows.push(h('p', { key: 'note', style: styles.note },
          t('unconfigured.note')))
        return h('div', null, ...rows)
      }

      rows.push(field('host', t('field.host'),
        snapshot.host === '0.0.0.0' ? t('host.wildcard') : String(snapshot.host)))
      rows.push(field('port', t('field.port'), String(snapshot.port)))

      if (snapshot.state === 'listening') {
        if (snapshot.host === '0.0.0.0') {
          rows.push(h('p', { key: 'warning', style: styles.warning },
            t('host.wildcard.warning')))
          rows.push(field('apps', t('field.appUrls'),
            snapshot.appUrls.length > 0 ? urls(snapshot.appUrls) : t('no.candidates')))
        } else if (snapshot.url) {
          rows.push(field('url', t('field.url'),
            h('code', { style: styles.code, 'data-dsh-mobile-url': snapshot.url }, snapshot.url)))
        }
      } else if (snapshot.state === 'retrying') {
        rows.push(field('attempts', t('field.attempts'), t('attempts.value', { count: snapshot.attempts })))
        if (snapshot.message) rows.push(field('message', t('field.message'), snapshot.message))
        if (snapshot.code) rows.push(field('code', t('field.code'), snapshot.code))
      } else if (snapshot.state === 'failed') {
        rows.push(field('stage', t('field.stage'),
          snapshot.stage === 'runtime' ? t('stage.runtime') : t('stage.bind')))
        rows.push(field('attempts', t('field.attempts'), t('attempts.value', { count: snapshot.attempts })))
        if (snapshot.message) rows.push(field('message', t('field.message'), snapshot.message))
        if (snapshot.code) rows.push(field('code', t('field.code'), snapshot.code))
      }

      return h('div', null, ...rows)
    }

    function DshMobilePage(props) {
      const t = props.t
      const [snapshot, setSnapshot] = React.useState(null)
      const [error, setError] = React.useState(null)
      const [refreshing, setRefreshing] = React.useState(false)
      const alive = React.useRef(true)
      const request = React.useRef({ busy: false, controller: null })

      const load = React.useCallback(async manual => {
        if (request.current.busy) return
        request.current.busy = true
        const controller = new AbortController()
        request.current.controller = controller
        if (manual) setRefreshing(true)
        try {
          const response = await fetch(STATUS_PATH, {
            cache: 'no-store',
            credentials: 'same-origin',
            signal: controller.signal,
          })
          if (!alive.current) return
          if (response.status === 503) {
            setSnapshot(null)
            setError(null)
            return
          }
          if (response.status === 401) {
            setSnapshot(null)
            setError(t('error.login'))
            return
          }
          if (!response.ok) throw new Error(`HTTP ${response.status}`)
          const data = await response.json()
          if (!alive.current) return
          if (!data || data.version !== 1) throw new Error(t('error.unknownVersion'))
          setSnapshot(data)
          setError(null)
        } catch (caught) {
          if (controller.signal.aborted || !alive.current) return
          setSnapshot(null)
          setError(caught && caught.message ? String(caught.message) : t('error.generic'))
        } finally {
          request.current.busy = false
          if (request.current.controller === controller) request.current.controller = null
          if (alive.current) setRefreshing(false)
        }
      }, [t])

      React.useEffect(() => {
        alive.current = true
        load(false)
        const timer = setInterval(() => { load(false) }, REFRESH_MS)
        return () => {
          alive.current = false
          clearInterval(timer)
          request.current.controller?.abort()
        }
      }, [load])

      const children = [
        h('header', { key: 'header', style: { marginBottom: 0 } },
          h('h1', { style: styles.title }, t('page.title')),
          h('p', { style: styles.subtitle }, t('page.subtitle'))),
      ]

      if (error) {
        children.push(h('div', {
          key: 'error',
          role: 'alert',
          'data-dsh-mobile-error': true,
          style: styles.error,
        }, t('error.refresh', { message: error })))
      }

      if (snapshot) {
        const title = STATE_KEY[snapshot.state]
          ? t(STATE_KEY[snapshot.state])
          : t('state.unknown', { state: snapshot.state })
        children.push(h('section', {
          key: 'status',
          'data-dsh-mobile-state': snapshot.state,
          'aria-live': 'polite',
          style: styles.card,
        },
        h('div', { style: styles.headingRow },
          h('span', {
            'aria-hidden': true,
            style: {
              ...styles.dot,
              background: STATE_COLOR[snapshot.state] || STATE_COLOR.unconfigured,
            },
          }),
          h('h2', { style: styles.stateTitle }, title)),
        h('dl', { style: styles.fields },
          h(StatusDetails, { snapshot, t }))))
      } else if (!error) {
        children.push(h('p', {
          key: 'loading',
          'data-dsh-mobile-loading': true,
          style: styles.note,
        }, t('loading')))
      }

      children.push(h('div', { key: 'actions', style: styles.actions },
        h('button', {
          type: 'button',
          onClick: () => { load(true) },
          disabled: refreshing,
          style: styles.button,
        }, refreshing ? t('button.refreshing') : t('button.refresh')),
        h('span', { style: styles.hint }, t('hint.poll'))))

      return h('div', {
        'data-dsh-mobile-page': true,
        style: styles.page,
      }, ...children)
    }

    return {
      inject: ['slots', 'locale'],
      apply(ctx) {
        ctx.effect(() => ctx.locale.register(NS, { zh: ZH, en: EN }), 'dsh-mobile: locale')
        const t = ctx.locale.bind(NS)
        ctx.slots.inject('sidebar.panellist', () => ctx.slots.register({
          name: 'sidebar.panellist',
          id: PANEL_ID,
          label: () => t('nav.label'),
          order: 20,
        }, DshMobilePanelIcon))
        ctx.slots.inject('main', () => ctx.slots.register({
          name: 'main',
          key: PANEL_ID,
          locale: NS,
        }, DshMobilePage))
      },
    }
  },
})
