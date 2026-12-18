window.__ModuleLoader__.load({
  id: 'dsh-mobile-gateway',
  factory(require) {
    const React = require('react')
    const h = React.createElement
    const PANEL_ID = 'dsh-mobile'
    const NS = 'dsh-mobile'
    const STATUS_PATH = '/dsh-mobile/status'
    const CONFIG_PATH = '/dsh-mobile/config'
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
      'form.heading': '监听配置',
      'form.customHint': '候选地址来自本机网卡；也可以直接输入自定义 IPv4 地址。',
      'candidates.label': '候选地址',
      'candidate.tailscale': 'Tailscale',
      'candidate.lan': '局域网',
      'candidate.loopback': '仅本机',
      'form.save': '保存',
      'form.saving': '保存中…',
      'form.cancel': '取消',
      'form.confirm': '保存会重启本插件并按新地址重建监听。确认保存？',
      'form.confirmSave': '确认保存',
      'form.wildcardWarning': '局域网可见：同一局域网内的设备都能访问这个端口。',
      'error.invalidHost': '监听地址必须是 IPv4 地址，例如 192.168.1.5。',
      'error.invalidPort': '端口必须是 1–65535 的整数。',
      'error.invalidBody': '保存请求的内容不完整。',
      'error.bodyTooLarge': '保存请求过大。',
      'error.unsupportedMediaType': '保存请求的格式不受支持。',
      'error.notEditable': '当前配置不可编辑：DSH 配置入口未就绪。',
      'error.saveFailed': '保存失败：{message}',
      'error.saveFailedGeneric': '保存失败，请稍后重试。',
      'error.saveUnconfirmed': '保存结果未确认，请刷新状态确认。',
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
      'form.heading': 'Listener configuration',
      'form.customHint': 'Candidates come from this computer’s interfaces; you can also type a custom IPv4 address.',
      'candidates.label': 'Address candidates',
      'candidate.tailscale': 'Tailscale',
      'candidate.lan': 'Local network',
      'candidate.loopback': 'This Mac only',
      'form.save': 'Save',
      'form.saving': 'Saving…',
      'form.cancel': 'Cancel',
      'form.confirm': 'Saving restarts this plugin and rebinds the listener. Save anyway?',
      'form.confirmSave': 'Confirm save',
      'form.wildcardWarning': 'Visible on the local network: any device on the same LAN can reach this port.',
      'error.invalidHost': 'The listen address must be an IPv4 address, such as 192.168.1.5.',
      'error.invalidPort': 'The port must be an integer between 1 and 65535.',
      'error.invalidBody': 'The save request is incomplete.',
      'error.bodyTooLarge': 'The save request is too large.',
      'error.unsupportedMediaType': 'The save request format is not supported.',
      'error.notEditable': 'This configuration is not editable: the DSH configuration editor is not available.',
      'error.saveFailed': 'Save failed: {message}',
      'error.saveFailedGeneric': 'Save failed. Please try again.',
      'error.saveUnconfirmed': 'The save result is not confirmed. Refresh the status to check.',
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
      formHeading: { margin: 0, fontSize: 16, fontWeight: 600 },
      formHint: { margin: '4px 0 0', fontSize: 12, lineHeight: 1.5, color: 'var(--dsw-alias-label-secondary)' },
      formField: { display: 'grid', gap: 6, marginTop: 12, minWidth: 0 },
      input: {
        boxSizing: 'border-box',
        width: '100%',
        minWidth: 0,
        padding: '7px 10px',
        border: '1px solid var(--dsw-alias-border-l2)',
        borderRadius: 8,
        background: 'var(--dsw-alias-bg-base)',
        color: 'var(--dsw-alias-label-primary)',
        font: 'inherit',
        fontSize: 14,
      },
      candidateRow: { display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 8 },
      candidateButton: {
        maxWidth: '100%',
        padding: '5px 10px',
        border: '1px solid var(--dsw-alias-border-l2)',
        borderRadius: 8,
        background: 'var(--dsw-alias-bg-layer-2)',
        color: 'var(--dsw-alias-label-primary)',
        font: 'inherit',
        fontSize: 13,
        cursor: 'pointer',
        overflowWrap: 'anywhere',
        textAlign: 'left',
      },
      fieldError: { margin: 0, fontSize: 12, lineHeight: 1.5, color: 'var(--dsw-alias-state-error-primary)' },
      confirm: {
        marginTop: 14,
        padding: '12px 14px',
        border: '1px solid var(--dsw-alias-state-warn-primary)',
        borderRadius: 10,
        display: 'grid',
        gap: 10,
      },
      disabled: { opacity: 0.6, cursor: 'default' },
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

    function saveErrorFor(code, payload, status) {
      if (code === 'invalid-host') return { field: 'host', key: 'error.invalidHost' }
      if (code === 'invalid-port') return { field: 'port', key: 'error.invalidPort' }
      if (code === 'invalid-body') return { key: 'error.invalidBody' }
      if (code === 'body-too-large') return { key: 'error.bodyTooLarge' }
      if (code === 'unsupported-media-type') return { key: 'error.unsupportedMediaType' }
      if (code === 'not-editable') return { key: 'error.notEditable' }
      if (code === 'save-failed') {
        const message = payload && typeof payload.message === 'string' && payload.message !== ''
          ? payload.message : ''
        return message === ''
          ? { key: 'error.saveFailedGeneric' }
          : { key: 'error.saveFailed', vars: { message } }
      }
      return { key: 'error.saveFailed', vars: { message: `HTTP ${status}` } }
    }

    function DshMobilePage(props) {
      const t = props.t
      const [snapshot, setSnapshot] = React.useState(null)
      const [error, setError] = React.useState(null)
      const [refreshing, setRefreshing] = React.useState(false)
      const [form, setForm] = React.useState({ host: '', port: '' })
      const [dirty, setDirty] = React.useState(false)
      const [confirming, setConfirming] = React.useState(false)
      const [saving, setSaving] = React.useState(false)
      const [saveError, setSaveError] = React.useState(null)
      const alive = React.useRef(true)
      const request = React.useRef({ busy: false, controller: null })
      const saveInFlight = React.useRef(false)
      const lastSnapshot = React.useRef(null)

      const load = React.useCallback(async manual => {
        if (request.current.busy || saveInFlight.current) return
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
            setError(t('error.login'))
            return
          }
          if (!response.ok) throw new Error(`HTTP ${response.status}`)
          const data = await response.json()
          if (!alive.current) return
          if (!data || data.version !== 2) throw new Error(t('error.unknownVersion'))
          setSnapshot(data)
          setError(null)
        } catch (caught) {
          if (controller.signal.aborted || !alive.current) return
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

      React.useEffect(() => {
        if (snapshot === null || dirty || saving) return
        if (lastSnapshot.current === snapshot) return
        lastSnapshot.current = snapshot
        const host = snapshot.host === null ? '' : String(snapshot.host)
        const port = String(snapshot.port)
        setForm(prev => prev.host === host && prev.port === port ? prev : { host, port })
      }, [snapshot, dirty, saving])

      const changeField = (field, value) => {
        setForm(prev => ({ ...prev, [field]: value }))
        setDirty(true)
        setConfirming(false)
        setSaveError(null)
      }

      const cancelEdit = () => {
        if (saving) return
        setConfirming(false)
        setSaveError(null)
        setDirty(false)
        if (snapshot !== null) {
          lastSnapshot.current = snapshot
          setForm({ host: snapshot.host ?? '', port: String(snapshot.port) })
        }
      }

      const save = async () => {
        if (saveInFlight.current) return
        saveInFlight.current = true
        setSaving(true)
        setSaveError(null)
        let saved = false
        try {
          const response = await fetch(CONFIG_PATH, {
            method: 'POST',
            credentials: 'same-origin',
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify({ host: form.host, port: form.port }),
          })
          if (!alive.current) return
          if (response.status === 401) {
            setSaveError({ key: 'error.login' })
            return
          }
          if (!response.ok) {
            let payload = null
            try { payload = await response.json() } catch { payload = null }
            if (!alive.current) return
            setSaveError(saveErrorFor(payload && payload.error, payload, response.status))
            return
          }
          const data = await response.json()
          if (!alive.current) return
          if (!data || data.ok !== true) throw new Error(t('error.unknownVersion'))
          saved = true
          setConfirming(false)
          setDirty(false)
          setSaveError(null)
          if (typeof data.host === 'string' && typeof data.port === 'number') {
            setForm({ host: data.host, port: String(data.port) })
          }
        } catch {
          if (alive.current) setSaveError({ key: 'error.saveUnconfirmed' })
        } finally {
          saveInFlight.current = false
          if (alive.current) setSaving(false)
        }
        if (saved && alive.current) load(false)
      }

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

      if (snapshot) {
        const candidateList = Array.isArray(snapshot.candidates) ? snapshot.candidates : []
        const wildcard = form.host.trim() === '0.0.0.0'
        const hostError = saveError && saveError.field === 'host' ? t(saveError.key, saveError.vars) : null
        const portError = saveError && saveError.field === 'port' ? t(saveError.key, saveError.vars) : null
        const generalSaveError = saveError && !saveError.field ? t(saveError.key, saveError.vars) : null
        const disabledButton = saving ? styles.disabled : {}

        const candidateNodes = candidateList.map(candidate => h('button', {
          type: 'button',
          key: `${candidate.kind}:${candidate.host}`,
          'data-dsh-mobile-candidate': candidate.host,
          onClick: () => { changeField('host', candidate.host) },
          disabled: saving,
          style: { ...styles.candidateButton, ...disabledButton },
        }, `${t(`candidate.${candidate.kind}`)} · ${candidate.host}`))

        candidateNodes.push(h('button', {
          type: 'button',
          key: 'candidate:0.0.0.0',
          'data-dsh-mobile-candidate': '0.0.0.0',
          onClick: () => { changeField('host', '0.0.0.0') },
          disabled: saving,
          style: { ...styles.candidateButton, ...disabledButton },
        }, t('host.wildcard')))

        const formChildren = [
          h('h2', { key: 'formHeading', style: styles.formHeading }, t('form.heading')),
          h('p', { key: 'formHint', style: styles.formHint }, t('form.customHint')),
          h('div', { key: 'hostField', style: styles.formField },
            h('label', { htmlFor: 'dsh-mobile-host', style: styles.label }, t('field.host')),
            h('input', {
              id: 'dsh-mobile-host',
              type: 'text',
              value: form.host,
              onChange: event => { changeField('host', event.target.value) },
              disabled: saving,
              'aria-label': t('field.host'),
              'data-dsh-mobile-host-input': true,
              style: styles.input,
            }),
            hostError && h('p', {
              key: 'hostError',
              role: 'alert',
              'data-dsh-mobile-field-error': 'host',
              style: styles.fieldError,
            }, hostError)),
          h('div', { key: 'candidates', style: styles.formField },
            h('span', { style: styles.label }, t('candidates.label')),
            h('div', { style: styles.candidateRow }, ...candidateNodes)),
          wildcard && h('p', {
            key: 'wildcardWarning',
            role: 'alert',
            'data-dsh-mobile-wildcard-warning': true,
            style: styles.warning,
          }, t('form.wildcardWarning')),
          h('div', { key: 'portField', style: styles.formField },
            h('label', { htmlFor: 'dsh-mobile-port', style: styles.label }, t('field.port')),
            h('input', {
              id: 'dsh-mobile-port',
              type: 'text',
              inputMode: 'numeric',
              value: form.port,
              onChange: event => { changeField('port', event.target.value) },
              disabled: saving,
              'aria-label': t('field.port'),
              'data-dsh-mobile-port-input': true,
              style: styles.input,
            }),
            portError && h('p', {
              key: 'portError',
              role: 'alert',
              'data-dsh-mobile-field-error': 'port',
              style: styles.fieldError,
            }, portError)),
        ]

        if (generalSaveError) {
          formChildren.push(h('div', {
            key: 'saveError',
            role: 'alert',
            'data-dsh-mobile-save-error': true,
            style: styles.error,
          }, generalSaveError))
        }

        if (confirming) {
          formChildren.push(h('div', {
            key: 'confirm',
            'data-dsh-mobile-confirm': true,
            style: styles.confirm,
          },
          h('p', { style: styles.note }, t('form.confirm')),
          wildcard && h('p', { style: styles.warning }, t('form.wildcardWarning')),
          h('div', { style: styles.actions },
            h('button', {
              type: 'button',
              'data-dsh-mobile-confirm-save': true,
              onClick: () => { void save() },
              disabled: saving,
              style: { ...styles.button, ...disabledButton },
            }, saving ? t('form.saving') : t('form.confirmSave')),
            h('button', {
              type: 'button',
              'data-dsh-mobile-confirm-cancel': true,
              onClick: () => { if (!saving) setConfirming(false) },
              disabled: saving,
              style: { ...styles.button, ...disabledButton },
            }, t('form.cancel')))))
        } else {
          formChildren.push(h('div', { key: 'formActions', style: styles.actions },
            h('button', {
              type: 'button',
              'data-dsh-mobile-save': true,
              onClick: () => { setConfirming(true); setSaveError(null) },
              disabled: saving,
              style: { ...styles.button, ...disabledButton },
            }, t('form.save')),
            h('button', {
              type: 'button',
              'data-dsh-mobile-cancel': true,
              onClick: cancelEdit,
              disabled: saving,
              style: { ...styles.button, ...disabledButton },
            }, t('form.cancel'))))
        }

        children.push(h('section', {
          key: 'config',
          'data-dsh-mobile-config-form': true,
          style: styles.card,
        }, ...formChildren))
      }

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
