;; Forecast-Adjuster Contract
;; Auto-corrects future estimates with confidence bands based on historical bias

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-no-data (err u203))
(define-constant err-calculation-error (err u204))

;; Confidence level constants (percentages)
(define-constant confidence-high u95)
(define-constant confidence-medium u80)
(define-constant confidence-low u60)

;; Data Variables
(define-data-var adjustment-counter uint u0)
(define-data-var total-adjustments uint u0)
(define-data-var global-confidence uint u50)

;; Data Maps
;; Store adjustment records
(define-map adjustments
  { adjustment-id: uint }
  {
    user: principal,
    task-type: (string-ascii 50),
    original-estimate: uint,
    adjusted-estimate: uint,
    confidence-level: uint,
    lower-bound: uint,
    upper-bound: uint,
    bias-applied: int,
    timestamp: uint,
    verified: bool
  }
)

;; Store adjustment factors by task type
(define-map adjustment-factors
  { task-type: (string-ascii 50) }
  {
    bias-factor: int,
    variance: uint,
    sample-size: uint,
    last-updated: uint,
    reliability-score: uint
  }
)

;; Store user-specific adjustment preferences
(define-map user-adjustments
  { user: principal }
  {
    personal-bias: int,
    use-global-data: bool,
    confidence-preference: uint,
    total-forecasts: uint,
    accurate-forecasts: uint
  }
)

;; Store confidence band calculations
(define-map confidence-bands
  { task-type: (string-ascii 50), confidence-level: uint }
  {
    multiplier: uint,
    lower-adjust: int,
    upper-adjust: int
  }
)

;; Historical verification tracking
(define-map verification-history
  { adjustment-id: uint }
  {
    actual-time: uint,
    was-within-bounds: bool,
    accuracy-delta: int,
    verified-at: uint
  }
)

;; Private Functions

;; Apply bias adjustment to estimate
(define-private (apply-bias-adjustment (estimate uint) (bias-factor int))
  (let
    (
      (adjustment (/ (* (to-int estimate) bias-factor) 100))
      (adjusted (+ (to-int estimate) adjustment))
    )
    (if (>= adjusted 0)
      (to-uint adjusted)
      u1)
  )
)

;; Calculate confidence bounds
(define-private (calculate-bounds (adjusted-estimate uint) (variance uint) (confidence uint))
  (let
    (
      (variance-factor (if (>= confidence u90)
                        u30
                        (if (>= confidence u70)
                          u20
                          u10)))
      (spread (/ (* adjusted-estimate variance-factor) u100))
      (lower (if (> adjusted-estimate spread)
               (- adjusted-estimate spread)
               u1))
      (upper (+ adjusted-estimate spread))
    )
    { lower: lower, upper: upper }
  )
)

;; Calculate reliability score based on sample size
(define-private (calculate-reliability (sample-size uint))
  (if (>= sample-size u50)
    u95
    (if (>= sample-size u20)
      u80
      (if (>= sample-size u10)
        u60
        (if (>= sample-size u5)
          u40
          u20))))
)

;; Update user forecast accuracy
(define-private (update-user-accuracy (user principal) (was-accurate bool))
  (let
    (
      (current (default-to
        { personal-bias: 0, use-global-data: true, confidence-preference: u80, total-forecasts: u0, accurate-forecasts: u0 }
        (map-get? user-adjustments { user: user })))
      (new-total (+ (get total-forecasts current) u1))
      (new-accurate (if was-accurate
                      (+ (get accurate-forecasts current) u1)
                      (get accurate-forecasts current)))
    )
    (map-set user-adjustments
      { user: user }
      {
        personal-bias: (get personal-bias current),
        use-global-data: (get use-global-data current),
        confidence-preference: (get confidence-preference current),
        total-forecasts: new-total,
        accurate-forecasts: new-accurate
      }
    )
  )
)

;; Public Functions

;; Set adjustment factor for a task type
(define-public (set-adjustment-factor (task-type (string-ascii 50)) (bias-factor int) (variance uint) (sample-size uint))
  (let
    (
      (reliability (calculate-reliability sample-size))
    )
    (asserts! (> (len task-type) u0) err-invalid-input)
    (asserts! (> sample-size u0) err-invalid-input)
    
    (map-set adjustment-factors
      { task-type: task-type }
      {
        bias-factor: bias-factor,
        variance: variance,
        sample-size: sample-size,
        last-updated: stacks-block-height,
        reliability-score: reliability
      }
    )
    (ok true)
  )
)

;; Get adjusted estimate with confidence bands
(define-public (get-adjusted-estimate (task-type (string-ascii 50)) (original-estimate uint))
  (let
    (
      (factor-data (map-get? adjustment-factors { task-type: task-type }))
      (user-prefs (default-to
        { personal-bias: 0, use-global-data: true, confidence-preference: u80, total-forecasts: u0, accurate-forecasts: u0 }
        (map-get? user-adjustments { user: tx-sender })))
    )
    (asserts! (> original-estimate u0) err-invalid-input)
    (asserts! (is-some factor-data) err-no-data)
    
    (let
      (
        (factor (unwrap-panic factor-data))
        (bias (get bias-factor factor))
        (variance (get variance factor))
        (confidence (get confidence-preference user-prefs))
        (adjusted (apply-bias-adjustment original-estimate bias))
        (bounds (calculate-bounds adjusted variance confidence))
        (adjustment-id (+ (var-get adjustment-counter) u1))
      )
      (map-set adjustments
        { adjustment-id: adjustment-id }
        {
          user: tx-sender,
          task-type: task-type,
          original-estimate: original-estimate,
          adjusted-estimate: adjusted,
          confidence-level: confidence,
          lower-bound: (get lower bounds),
          upper-bound: (get upper bounds),
          bias-applied: bias,
          timestamp: stacks-block-height,
          verified: false
        }
      )
      
      (var-set adjustment-counter adjustment-id)
      (var-set total-adjustments (+ (var-get total-adjustments) u1))
      
      (ok {
        adjustment-id: adjustment-id,
        original: original-estimate,
        adjusted: adjusted,
        lower-bound: (get lower bounds),
        upper-bound: (get upper bounds),
        confidence: confidence
      })
    )
  )
)

;; Verify adjustment accuracy after task completion
(define-public (verify-adjustment (adjustment-id uint) (actual-time uint))
  (let
    (
      (adjustment (map-get? adjustments { adjustment-id: adjustment-id }))
    )
    (asserts! (is-some adjustment) err-not-found)
    (asserts! (> actual-time u0) err-invalid-input)
    
    (let
      (
        (adj (unwrap-panic adjustment))
        (within-bounds (and
                        (>= actual-time (get lower-bound adj))
                        (<= actual-time (get upper-bound adj))))
        (delta (- (to-int actual-time) (to-int (get adjusted-estimate adj))))
      )
      (asserts! (is-eq (get user adj) tx-sender) err-owner-only)
      (asserts! (not (get verified adj)) err-invalid-input)
      
      (map-set adjustments
        { adjustment-id: adjustment-id }
        (merge adj { verified: true })
      )
      
      (map-set verification-history
        { adjustment-id: adjustment-id }
        {
          actual-time: actual-time,
          was-within-bounds: within-bounds,
          accuracy-delta: delta,
          verified-at: stacks-block-height
        }
      )
      
      (update-user-accuracy tx-sender within-bounds)
      
      (ok within-bounds)
    )
  )
)

;; Set user preferences for adjustments
(define-public (set-user-preferences (personal-bias int) (use-global bool) (confidence uint))
  (begin
    (asserts! (and (>= confidence u50) (<= confidence u100)) err-invalid-input)
    
    (let
      (
        (current (default-to
          { personal-bias: 0, use-global-data: true, confidence-preference: u80, total-forecasts: u0, accurate-forecasts: u0 }
          (map-get? user-adjustments { user: tx-sender })))
      )
      (map-set user-adjustments
        { user: tx-sender }
        {
          personal-bias: personal-bias,
          use-global-data: use-global,
          confidence-preference: confidence,
          total-forecasts: (get total-forecasts current),
          accurate-forecasts: (get accurate-forecasts current)
        }
      )
      (ok true)
    )
  )
)

;; Read-only Functions

;; Get adjustment factor for task type
(define-read-only (get-adjustment-factor (task-type (string-ascii 50)))
  (ok (map-get? adjustment-factors { task-type: task-type }))
)

;; Get adjustment details
(define-read-only (get-adjustment-details (adjustment-id uint))
  (ok (map-get? adjustments { adjustment-id: adjustment-id }))
)

;; Get user preferences
(define-read-only (get-user-preferences (user principal))
  (ok (map-get? user-adjustments { user: user }))
)

;; Get verification history
(define-read-only (get-verification (adjustment-id uint))
  (ok (map-get? verification-history { adjustment-id: adjustment-id }))
)

;; Get user forecast accuracy rate
(define-read-only (get-user-accuracy-rate (user principal))
  (let
    (
      (prefs (map-get? user-adjustments { user: user }))
    )
    (if (is-some prefs)
      (let
        (
          (data (unwrap-panic prefs))
          (total (get total-forecasts data))
          (accurate (get accurate-forecasts data))
        )
        (ok (if (> total u0)
              (/ (* accurate u100) total)
              u0))
      )
      (ok u0)
    )
  )
)

;; Get system statistics
(define-read-only (get-system-statistics)
  (ok {
    total-adjustments: (var-get total-adjustments),
    adjustment-counter: (var-get adjustment-counter),
    global-confidence: (var-get global-confidence)
  })
)

;; Calculate recommended estimate based on multiple factors
(define-read-only (get-recommended-estimate (task-type (string-ascii 50)) (base-estimate uint) (user principal))
  (let
    (
      (factor-data (map-get? adjustment-factors { task-type: task-type }))
      (user-data (map-get? user-adjustments { user: user }))
    )
    (if (and (is-some factor-data) (is-some user-data))
      (let
        (
          (factor (unwrap-panic factor-data))
          (user-pref (unwrap-panic user-data))
          (bias (if (get use-global-data user-pref)
                  (get bias-factor factor)
                  (get personal-bias user-pref)))
          (adjusted (apply-bias-adjustment base-estimate bias))
        )
        (ok {
          recommended: adjusted,
          reliability: (get reliability-score factor),
          bias-used: bias
        })
      )
      (ok {
        recommended: base-estimate,
        reliability: u0,
        bias-used: 0
      })
    )
  )
)

;; title: forecast-adjuster
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

