window.__ModuleLoader__.load({
  id: 'dsh-mobile-gateway',
  factory(require) {
    const React = require('react')
    const h = React.createElement
    const PANEL_ID = 'dsh-mobile'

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

    function DshMobilePage() {
      return h('div', {
        'data-dsh-mobile-page': true,
        style: {
          padding: '24px 28px',
          color: 'var(--dsw-alias-label-primary)',
          background: 'var(--dsw-alias-bg-base)',
          boxSizing: 'border-box',
          minHeight: '100%',
        },
      }, 'DSH Mobile')
    }

    return {
      inject: ['slots'],
      apply(ctx) {
        ctx.slots.inject('sidebar.panellist', () => ctx.slots.register({
          name: 'sidebar.panellist',
          id: PANEL_ID,
          label: 'DSH Mobile',
          order: 20,
        }, DshMobilePanelIcon))
        ctx.slots.inject('main', () => ctx.slots.register({
          name: 'main',
          key: PANEL_ID,
        }, DshMobilePage))
      },
    }
  },
})
