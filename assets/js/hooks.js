const MOTION_STORAGE_KEY = 'tr:motion'

const reducedMotionEnabled = () =>
  document.documentElement.getAttribute('data-motion') === 'off' ||
  window.matchMedia?.('(prefers-reduced-motion: reduce)').matches

const setMotionPreference = (preference) => {
  if (preference === 'off') {
    window.localStorage?.setItem(MOTION_STORAGE_KEY, 'off')
    document.documentElement.setAttribute('data-motion', 'off')
  } else {
    window.localStorage?.setItem(MOTION_STORAGE_KEY, 'on')
    document.documentElement.removeAttribute('data-motion')
  }

  window.dispatchEvent(new CustomEvent('tr:motion-change', { detail: { preference } }))
}

const readMotionPreference = () =>
  window.localStorage?.getItem(MOTION_STORAGE_KEY) === 'off' ? 'off' : 'on'

const SpringReveal = {
  mounted() {
    const el = this.el
    if (reducedMotionEnabled()) {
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

    if (reducedMotionEnabled()) {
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
    if (reducedMotionEnabled()) return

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
    if (reducedMotionEnabled()) {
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

      if (!reducedMotionEnabled()) {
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

const CTAImpulse = {
  mounted() {
    if (reducedMotionEnabled()) return

    let y = 0
    let v = 0
    const stiffness = 0.15
    const damping = 0.84
    this._frame = null

    const animate = () => {
      const force = -stiffness * y
      v = (v + force) * damping
      y += v
      this.el.style.transform = `translateY(${y}px) scale(${1 - Math.min(Math.abs(y) * 0.01, 0.02)})`

      if (Math.abs(y) > 0.12 || Math.abs(v) > 0.12) {
        this._frame = requestAnimationFrame(animate)
      } else {
        this.el.style.transform = 'translateY(0) scale(1)'
        this._frame = null
      }
    }

    const impulse = (amount) => {
      y += amount
      if (!this._frame) this._frame = requestAnimationFrame(animate)
    }

    this._onEnter = () => impulse(-2.8)
    this._onLeave = () => impulse(1.2)
    this._onDown = () => impulse(-5.2)

    this.el.addEventListener('mouseenter', this._onEnter)
    this.el.addEventListener('mouseleave', this._onLeave)
    this.el.addEventListener('mousedown', this._onDown)
  },
  destroyed() {
    if (this._frame) cancelAnimationFrame(this._frame)
    this.el.removeEventListener('mouseenter', this._onEnter)
    this.el.removeEventListener('mouseleave', this._onLeave)
    this.el.removeEventListener('mousedown', this._onDown)
  },
}

const MotionToggle = {
  mounted() {
    this.labelEl = this.el.querySelector('[data-role="motion-label"]')
    this._onClick = () => {
      const nextPreference = readMotionPreference() === 'off' ? 'on' : 'off'
      setMotionPreference(nextPreference)
      this._render()
    }
    this._onMotionChange = () => this._render()

    this.el.addEventListener('click', this._onClick)
    window.addEventListener('tr:motion-change', this._onMotionChange)
    this._render()
  },
  destroyed() {
    this.el.removeEventListener('click', this._onClick)
    window.removeEventListener('tr:motion-change', this._onMotionChange)
  },
  _render() {
    const motionOff = readMotionPreference() === 'off'

    this.el.setAttribute('aria-pressed', motionOff ? 'true' : 'false')
    this.el.classList.toggle('active', motionOff)

    if (this.labelEl) {
      this.labelEl.textContent = motionOff ? 'Animace vypnuté' : 'Animace zapnuté'
    }
  },
}

const SlotRangePicker = {
  mounted() {
    this.slotMinutes = parseInt(this.el.dataset.slotMinutes || '30', 10)
    this.drag = { active: false, start: null, end: null, pointerId: null, moved: false }
    this._suppressClick = false
    this._previewClearTimer = null

    this._onPointerDown = (event) => {
      const slot = this._slotFromEvent(event)
      if (!slot) return

      this._cancelPreviewClear()
      const data = this._slotData(slot)
      this.drag = {
        active: true,
        start: data,
        end: data,
        pointerId: event.pointerId ?? null,
        moved: false,
      }

      if (typeof slot.setPointerCapture === 'function' && event.pointerId !== undefined) {
        try {
          slot.setPointerCapture(event.pointerId)
        } catch (_error) {
          // Ignore browsers/devices that don't allow capture for this target.
        }
      }

      this._renderPreview()
      event.preventDefault()
    }

    this._onPointerMove = (event) => {
      if (!this.drag.active || !this.drag.start) return
      if (this.drag.pointerId !== null && event.pointerId !== this.drag.pointerId) return

      const slot = this._slotFromPoint(event.clientX, event.clientY)
      if (!slot) return

      const data = this._slotData(slot)
      if (!this._sameLane(this.drag.start, data)) return
      if (!this._rangeIsSelectable(this.drag.start, data)) return
      if (this.drag.end && data.minuteOfDay == this.drag.end.minuteOfDay) return

      this.drag.end = data
      this.drag.moved = true
      this._renderPreview()
      event.preventDefault()
    }

    this._onPointerUp = (event) => {
      this._finishDrag(event, false)
    }

    this._onPointerCancel = (event) => {
      this._finishDrag(event, true)
    }

    this._onClickCapture = (event) => {
      if (!this._suppressClick) return

      const slot = event.target.closest('.calendar-slot')
      if (!slot || !this.el.contains(slot)) return

      event.preventDefault()
      event.stopPropagation()
      this._suppressClick = false
    }

    this.el.addEventListener('pointerdown', this._onPointerDown)
    window.addEventListener('pointermove', this._onPointerMove)
    window.addEventListener('pointerup', this._onPointerUp)
    window.addEventListener('pointercancel', this._onPointerCancel)
    this.el.addEventListener('click', this._onClickCapture, true)
  },
  updated() {
    this._cancelPreviewClear()
    this._clearPreview()
  },
  destroyed() {
    this.el.removeEventListener('pointerdown', this._onPointerDown)
    window.removeEventListener('pointermove', this._onPointerMove)
    window.removeEventListener('pointerup', this._onPointerUp)
    window.removeEventListener('pointercancel', this._onPointerCancel)
    this.el.removeEventListener('click', this._onClickCapture, true)
    this._cancelPreviewClear()
  },
  _finishDrag(event, cancelled) {
    if (!this.drag.active || !this.drag.start || !this.drag.end) return
    if (
      this.drag.pointerId !== null &&
      event &&
      event.pointerId !== undefined &&
      event.pointerId !== this.drag.pointerId
    ) {
      return
    }

    const dragStart = this.drag.start
    const dragEnd = this.drag.end
    const movedRange = dragStart.minuteOfDay !== dragEnd.minuteOfDay || this.drag.moved

    this.drag.active = false

    if (!cancelled && this._rangeIsSelectable(dragStart, dragEnd)) {
      const { start, end } = this._ordered(dragStart, dragEnd)
      this.pushEvent('select_range', {
        suite: start.suite,
        court: start.court,
        start_time: start.time,
        end_time: end.time,
      })

      if (movedRange) {
        this._suppressClick = true
        window.setTimeout(() => {
          this._suppressClick = false
        }, 220)
      }

      this._schedulePreviewClear()
    } else {
      this._clearPreview()
    }

    this.drag = { active: false, start: null, end: null, pointerId: null, moved: false }
  },
  _schedulePreviewClear() {
    this._cancelPreviewClear()
    this._previewClearTimer = window.setTimeout(() => {
      this._clearPreview()
      this._previewClearTimer = null
    }, 1200)
  },
  _cancelPreviewClear() {
    if (!this._previewClearTimer) return
    clearTimeout(this._previewClearTimer)
    this._previewClearTimer = null
  },
  _slotFromEvent(event) {
    const slot = event.target.closest('.calendar-slot.status-available:not(:disabled)')
    if (!slot || !this.el.contains(slot)) return null
    return slot
  },
  _slotFromPoint(clientX, clientY) {
    const element = document.elementFromPoint(clientX, clientY)
    if (!element) return null

    const slot = element.closest('.calendar-slot.status-available:not(:disabled)')
    if (!slot || !this.el.contains(slot)) return null
    return slot
  },
  _slotData(slot) {
    return {
      suite: slot.dataset.suite,
      court: slot.dataset.court,
      time: slot.dataset.time,
      minuteOfDay: parseInt(slot.dataset.minuteOfDay || '0', 10),
    }
  },
  _sameLane(a, b) {
    return a.suite === b.suite && a.court === b.court
  },
  _ordered(a, b) {
    if (a.minuteOfDay <= b.minuteOfDay) return { start: a, end: b }
    return { start: b, end: a }
  },
  _rangeIsSelectable(a, b) {
    if (!this._sameLane(a, b)) return false

    const { start, end } = this._ordered(a, b)
    const available = this._availableMinutes(start.suite, start.court)

    for (let minute = start.minuteOfDay; minute <= end.minuteOfDay; minute += this.slotMinutes) {
      if (!available.has(minute)) return false
    }

    return true
  },
  _availableMinutes(suite, court) {
    const minutes = new Set()

    this.el
      .querySelectorAll(
        `.calendar-slot.status-available[data-suite="${suite}"][data-court="${court}"]:not(:disabled)`,
      )
      .forEach((slot) => {
        minutes.add(parseInt(slot.dataset.minuteOfDay || '0', 10))
      })

    return minutes
  },
  _renderPreview() {
    this._clearPreview()

    if (!this.drag.start || !this.drag.end) return

    const { start, end } = this._ordered(this.drag.start, this.drag.end)

    this.el
      .querySelectorAll(
        `.calendar-slot[data-suite="${start.suite}"][data-court="${start.court}"]:not(:disabled)`,
      )
      .forEach((slot) => {
        const minute = parseInt(slot.dataset.minuteOfDay || '0', 10)
        if (minute >= start.minuteOfDay && minute <= end.minuteOfDay) {
          slot.classList.add('range-preview')
        }
      })
  },
  _clearPreview() {
    this.el.querySelectorAll('.calendar-slot.range-preview').forEach((slot) => {
      slot.classList.remove('range-preview')
    })
  },
}

export const hooks = {
  SpringReveal,
  ScoreTick,
  BallPhysics,
  CourtDraw,
  CelebrateBooking,
  CTAImpulse,
  MotionToggle,
  SlotRangePicker,
}
