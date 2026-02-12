const SpringReveal = {
  mounted() {
    const el = this.el
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) {
      el.style.opacity = '1'
      return
    }

    const delay = parseInt(el.dataset.stagger || '0', 10)

    setTimeout(() => {
      let x = 18
      let v = 0
      const stiffness = 0.1
      const damping = 0.78

      const animate = () => {
        const force = -stiffness * x
        v = (v + force) * damping
        x = x + v
        const y = Math.max(-28, x)
        el.style.transform = `translateY(${y}px)`
        el.style.opacity = `${1 - Math.min(Math.abs(y) / 28, 1)}`
        if (Math.abs(x) > 0.15 || Math.abs(v) > 0.15) {
          requestAnimationFrame(animate)
        } else {
          el.style.transform = 'translateY(0)'
          el.style.opacity = '1'
          el.style.willChange = 'auto'
        }
      }

      el.style.willChange = 'transform, opacity'
      el.style.opacity = '0'
      requestAnimationFrame(animate)
    }, delay)
  },
}

const ScoreTick = {
  mounted() {
    this._animate()
  },
  updated() {
    this._animate()
  },
  _animate() {
    const el = this.el
    const target = parseInt(el.dataset.target ?? el.textContent, 10)
    if (isNaN(target)) return
    const duration = parseInt(el.dataset.duration || '800', 10)
    const start = performance.now()

    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) {
      el.textContent = target
      return
    }

    const tick = (now) => {
      const elapsed = now - start
      const progress = Math.min(elapsed / duration, 1)
      const eased = 1 - Math.pow(1 - progress, 3)
      el.textContent = Math.round(target * eased)
      if (progress < 1) requestAnimationFrame(tick)
    }

    requestAnimationFrame(tick)
  },
}

const BallPhysics = {
  mounted() {
    const el = this.el
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) return

    let y = 0
    let vy = 0
    const gravity = 0.15
    const bounceFactor = -0.6

    const bounce = () => {
      vy += gravity
      y += vy
      if (y >= 0 && vy > 0) {
        vy *= bounceFactor
        y = 0
        if (Math.abs(vy) < 0.5) {
          vy = 0
          y = 0
          setTimeout(
            () => {
              vy = -(3 + Math.random() * 2)
            },
            2000 + Math.random() * 4000,
          )
        }
      }
      el.style.transform = `translateY(${y}px)`
      this._frame = requestAnimationFrame(bounce)
    }

    vy = -(4 + Math.random() * 2)
    this._frame = requestAnimationFrame(bounce)
  },
  destroyed() {
    cancelAnimationFrame(this._frame)
  },
}

const CourtDraw = {
  mounted() {
    const paths = this.el.querySelectorAll('.court-line')
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) {
      paths.forEach((p) => {
        p.style.strokeDashoffset = '0'
      })
      return
    }
    paths.forEach((path, i) => {
      const length = path.getTotalLength()
      path.style.strokeDasharray = length
      path.style.strokeDashoffset = length
      path.style.transition = `stroke-dashoffset 1.2s ${i * 0.15}s cubic-bezier(0.4, 0, 0.2, 1)`
      requestAnimationFrame(() => {
        path.style.strokeDashoffset = '0'
      })
    })
  },
}

const CelebrateBooking = {
  mounted() {
    this.handleEvent('celebrate_booking', (payload) => {
      this.el.style.setProperty('--celebrate', payload.color || '#c4a85a')
      this.el.classList.remove('celebrate')
      void this.el.offsetWidth
      this.el.classList.add('celebrate')

      if (!window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) {
        this._spawnParticles(6)
      }
    })
  },
  _spawnParticles(count) {
    const rect = this.el.getBoundingClientRect()
    const cx = rect.left + rect.width * 0.5
    const cy = rect.top + rect.height * 0.3

    for (let i = 0; i < count; i++) {
      const ball = document.createElement('div')
      ball.className = 'confetti-ball'
      ball.style.left = `${cx}px`
      ball.style.top = `${cy}px`
      ball.style.opacity = '1'
      document.body.appendChild(ball)

      const angle = (Math.PI * 2 * i) / count
      const speed = 2 + Math.random() * 3
      let vx = Math.cos(angle) * speed
      let vy = Math.sin(angle) * speed - 4
      let opacity = 1

      const animate = () => {
        vy += 0.12
        const r = ball.getBoundingClientRect()
        ball.style.left = `${r.left + vx}px`
        ball.style.top = `${r.top + vy}px`
        opacity -= 0.018
        ball.style.opacity = `${Math.max(0, opacity)}`
        if (opacity > 0) requestAnimationFrame(animate)
        else ball.remove()
      }

      requestAnimationFrame(animate)
    }
  },
}

export const hooks = { SpringReveal, ScoreTick, BallPhysics, CourtDraw, CelebrateBooking }
