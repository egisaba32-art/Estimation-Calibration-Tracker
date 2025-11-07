;; Estimate-vs-Actual-Analyzer Contract
;; Tracks and analyzes estimation accuracy for time-based tasks

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-unauthorized (err u104))

;; Data Variables
(define-data-var task-counter uint u0)
(define-data-var total-tasks uint u0)
(define-data-var total-bias-sum int 0)

;; Data Maps
;; Store individual task records
(define-map tasks
  { task-id: uint }
  {
    owner: principal,
    task-type: (string-ascii 50),
    estimated-hours: uint,
    actual-hours: uint,
    category: (string-ascii 50),
    completed: bool,
    timestamp: uint,
    bias-ratio: int
  }
)

;; Store aggregated statistics by task type
(define-map task-type-stats
  { task-type: (string-ascii 50) }
  {
    total-count: uint,
    total-estimated: uint,
    total-actual: uint,
    avg-bias-ratio: int,
    accuracy-score: uint
  }
)

;; Store user-specific statistics
(define-map user-stats
  { user: principal }
  {
    total-tasks: uint,
    completed-tasks: uint,
    avg-bias: int,
    accuracy-rating: uint
  }
)

;; Track category performance
(define-map category-performance
  { category: (string-ascii 50) }
  {
    task-count: uint,
    cumulative-bias: int,
    best-accuracy: uint,
    worst-accuracy: uint
  }
)

;; Private Functions

;; Calculate bias ratio: (actual - estimated) / estimated * 100
(define-private (calculate-bias (estimated uint) (actual uint))
  (let
    (
      (diff (- (to-int actual) (to-int estimated)))
      (ratio (if (> estimated u0)
               (/ (* diff 100) (to-int estimated))
               0))
    )
    ratio
  )
)

;; Calculate accuracy score (0-100)
(define-private (calculate-accuracy (estimated uint) (actual uint))
  (let
    (
      (diff (if (> actual estimated)
               (- actual estimated)
               (- estimated actual)))
      (error-rate (if (> estimated u0)
                    (/ (* diff u100) estimated)
                    u100))
      (accuracy (if (>= u100 error-rate)
                  (- u100 error-rate)
                  u0))
    )
    accuracy
  )
)

;; Update user statistics
(define-private (update-user-stats (user principal) (bias int) (accuracy uint))
  (let
    (
      (current-stats (default-to
        { total-tasks: u0, completed-tasks: u0, avg-bias: 0, accuracy-rating: u0 }
        (map-get? user-stats { user: user })))
      (new-total (+ (get total-tasks current-stats) u1))
      (new-completed (+ (get completed-tasks current-stats) u1))
      (new-avg-bias (/ (+ (* (get avg-bias current-stats) (to-int (get total-tasks current-stats))) bias) (to-int new-total)))
      (new-rating (/ (+ (* (get accuracy-rating current-stats) (get total-tasks current-stats)) accuracy) new-total))
    )
    (map-set user-stats
      { user: user }
      {
        total-tasks: new-total,
        completed-tasks: new-completed,
        avg-bias: new-avg-bias,
        accuracy-rating: new-rating
      }
    )
  )
)

;; Update task type statistics
(define-private (update-task-type-stats (task-type (string-ascii 50)) (estimated uint) (actual uint) (bias int) (accuracy uint))
  (let
    (
      (current-stats (default-to
        { total-count: u0, total-estimated: u0, total-actual: u0, avg-bias-ratio: 0, accuracy-score: u0 }
        (map-get? task-type-stats { task-type: task-type })))
      (new-count (+ (get total-count current-stats) u1))
      (new-estimated (+ (get total-estimated current-stats) estimated))
      (new-actual (+ (get total-actual current-stats) actual))
      (new-avg-bias (/ (+ (* (get avg-bias-ratio current-stats) (to-int (get total-count current-stats))) bias) (to-int new-count)))
      (new-accuracy (/ (+ (* (get accuracy-score current-stats) (get total-count current-stats)) accuracy) new-count))
    )
    (map-set task-type-stats
      { task-type: task-type }
      {
        total-count: new-count,
        total-estimated: new-estimated,
        total-actual: new-actual,
        avg-bias-ratio: new-avg-bias,
        accuracy-score: new-accuracy
      }
    )
  )
)

;; Public Functions

;; Record a new task with estimate and actual time
(define-public (record-task (task-type (string-ascii 50)) (estimated-hours uint) (actual-hours uint) (category (string-ascii 50)))
  (let
    (
      (task-id (+ (var-get task-counter) u1))
      (bias (calculate-bias estimated-hours actual-hours))
      (accuracy (calculate-accuracy estimated-hours actual-hours))
    )
    (asserts! (> estimated-hours u0) err-invalid-input)
    (asserts! (> actual-hours u0) err-invalid-input)
    (asserts! (> (len task-type) u0) err-invalid-input)
    (asserts! (> (len category) u0) err-invalid-input)
    
    (map-set tasks
      { task-id: task-id }
      {
        owner: tx-sender,
        task-type: task-type,
        estimated-hours: estimated-hours,
        actual-hours: actual-hours,
        category: category,
        completed: true,
        timestamp: stacks-block-height,
        bias-ratio: bias
      }
    )
    
    (var-set task-counter task-id)
    (var-set total-tasks (+ (var-get total-tasks) u1))
    (var-set total-bias-sum (+ (var-get total-bias-sum) bias))
    
    (update-user-stats tx-sender bias accuracy)
    (update-task-type-stats task-type estimated-hours actual-hours bias accuracy)
    
    (ok task-id)
  )
)

;; Get task details by ID
(define-read-only (get-task (task-id uint))
  (ok (map-get? tasks { task-id: task-id }))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats { user: user }))
)

;; Get task type statistics
(define-read-only (get-task-type-stats (task-type (string-ascii 50)))
  (ok (map-get? task-type-stats { task-type: task-type }))
)

;; Get overall system statistics
(define-read-only (get-system-stats)
  (ok {
    total-tasks: (var-get total-tasks),
    task-counter: (var-get task-counter),
    avg-global-bias: (if (> (var-get total-tasks) u0)
                       (/ (var-get total-bias-sum) (to-int (var-get total-tasks)))
                       0)
  })
)

;; Calculate bias for a specific user and task type
(define-read-only (get-user-type-bias (user principal) (task-type (string-ascii 50)))
  (let
    (
      (user-data (map-get? user-stats { user: user }))
      (type-data (map-get? task-type-stats { task-type: task-type }))
    )
    (ok {
      user-bias: (if (is-some user-data) (get avg-bias (unwrap-panic user-data)) 0),
      type-bias: (if (is-some type-data) (get avg-bias-ratio (unwrap-panic type-data)) 0)
    })
  )
)

;; Get accuracy rating for user
(define-read-only (get-user-accuracy (user principal))
  (let
    (
      (stats (map-get? user-stats { user: user }))
    )
    (if (is-some stats)
      (ok (get accuracy-rating (unwrap-panic stats)))
      (ok u0)
    )
  )
)

;; Admin function to update category performance
(define-public (update-category-stats (category (string-ascii 50)) (bias int) (accuracy uint))
  (let
    (
      (current (default-to
        { task-count: u0, cumulative-bias: 0, best-accuracy: u0, worst-accuracy: u100 }
        (map-get? category-performance { category: category })))
      (new-count (+ (get task-count current) u1))
      (new-bias (+ (get cumulative-bias current) bias))
      (new-best (if (> accuracy (get best-accuracy current)) accuracy (get best-accuracy current)))
      (new-worst (if (< accuracy (get worst-accuracy current)) accuracy (get worst-accuracy current)))
    )
    (map-set category-performance
      { category: category }
      {
        task-count: new-count,
        cumulative-bias: new-bias,
        best-accuracy: new-best,
        worst-accuracy: new-worst
      }
    )
    (ok true)
  )
)

;; Get category performance data
(define-read-only (get-category-stats (category (string-ascii 50)))
  (ok (map-get? category-performance { category: category }))
)

;; title: estimate-vs-actual-analyzer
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

