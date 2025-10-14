(define-constant ERR_INSUFFICIENT_BALANCE (err u300))
(define-constant ERR_ESCROW_NOT_FOUND (err u301))
(define-constant ERR_UNAUTHORIZED_ACCESS (err u302))
(define-constant ERR_FUNDS_ALREADY_RESERVED (err u303))
(define-constant ERR_INVALID_AMOUNT (err u304))

(define-data-var total-reserved uint u0)
(define-data-var total-available uint u0)

(define-map proposal-escrow
  uint
  {
    reserved-amount: uint,
    released-amount: uint,
    contractor: principal,
    status: (string-ascii 20),
    reserve-block: uint
  }
)

(define-map budget-allocations
  uint
  (list 20 { milestone-id: uint, amount: uint, released: bool })
)

(define-public (reserve-proposal-funds (proposal-id uint) (amount uint) (contractor principal))
  (let
    (
      (available-balance (- (stx-get-balance (as-contract tx-sender)) (var-get total-reserved)))
      (existing-escrow (map-get? proposal-escrow proposal-id))
    )
    (asserts! (is-none existing-escrow) ERR_FUNDS_ALREADY_RESERVED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= available-balance amount) ERR_INSUFFICIENT_BALANCE)
    
    (map-set proposal-escrow proposal-id
      {
        reserved-amount: amount,
        released-amount: u0,
        contractor: contractor,
        status: "reserved",
        reserve-block: stacks-block-height
      }
    )
    (var-set total-reserved (+ (var-get total-reserved) amount))
    (var-set total-available (- available-balance amount))
    (ok true)
  )
)

(define-public (allocate-milestone-budget (proposal-id uint) (milestone-id uint) (amount uint))
  (let
    (
      (escrow-data (unwrap! (map-get? proposal-escrow proposal-id) ERR_ESCROW_NOT_FOUND))
      (current-allocations (default-to (list) (map-get? budget-allocations proposal-id)))
      (new-allocation { milestone-id: milestone-id, amount: amount, released: false })
    )
    (asserts! (is-eq tx-sender (get contractor escrow-data)) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (is-eq (get status escrow-data) "reserved") ERR_UNAUTHORIZED_ACCESS)
    
    (map-set budget-allocations proposal-id
      (unwrap! (as-max-len? (append current-allocations new-allocation) u20) ERR_INVALID_AMOUNT)
    )
    (ok milestone-id)
  )
)

(define-public (release-milestone-funds (proposal-id uint) (milestone-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? proposal-escrow proposal-id) ERR_ESCROW_NOT_FOUND))
      (allocations (default-to (list) (map-get? budget-allocations proposal-id)))
      (milestone-allocation (unwrap! (find-milestone allocations milestone-id) ERR_INVALID_AMOUNT))
    )
    (asserts! (not (get released milestone-allocation)) ERR_FUNDS_ALREADY_RESERVED)
    
    (try! (as-contract 
      (stx-transfer? (get amount milestone-allocation) tx-sender (get contractor escrow-data))
    ))
    
    (map-set proposal-escrow proposal-id
      (merge escrow-data 
        { released-amount: (+ (get released-amount escrow-data) (get amount milestone-allocation)) }
      )
    )
    (var-set total-reserved (- (var-get total-reserved) (get amount milestone-allocation)))
    (ok (get amount milestone-allocation))
  )
)

(define-public (return-unused-funds (proposal-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? proposal-escrow proposal-id) ERR_ESCROW_NOT_FOUND))
      (unused-amount (- (get reserved-amount escrow-data) (get released-amount escrow-data)))
    )
    (asserts! (> unused-amount u0) ERR_INVALID_AMOUNT)
    
    (map-set proposal-escrow proposal-id
      (merge escrow-data { status: "completed" })
    )
    (var-set total-reserved (- (var-get total-reserved) unused-amount))
    (var-set total-available (+ (var-get total-available) unused-amount))
    (ok unused-amount)
  )
)

(define-private (find-milestone (allocations (list 20 { milestone-id: uint, amount: uint, released: bool })) (target-id uint))
  (fold find-milestone-fold allocations none)
)

(define-private (find-milestone-fold 
  (allocation { milestone-id: uint, amount: uint, released: bool })
  (acc (optional { milestone-id: uint, amount: uint, released: bool }))
)
  (if (is-some acc) acc
    (if (is-eq (get milestone-id allocation) u1) (some allocation) none)
  )
)

(define-read-only (get-escrow-status (proposal-id uint))
  (map-get? proposal-escrow proposal-id)
)

(define-read-only (get-available-funds)
  (- (stx-get-balance (as-contract tx-sender)) (var-get total-reserved))
)

(define-read-only (get-reserved-funds)
  (var-get total-reserved)
)

(define-read-only (get-milestone-allocations (proposal-id uint))
  (map-get? budget-allocations proposal-id)
)