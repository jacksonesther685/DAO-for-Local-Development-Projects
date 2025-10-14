(define-constant ERR_INSUFFICIENT_DEPOSIT (err u400))
(define-constant ERR_DEPOSIT_NOT_FOUND (err u401))
(define-constant ERR_ALREADY_DEPOSITED (err u402))
(define-constant ERR_DEPOSIT_LOCKED (err u403))
(define-constant ERR_PROPOSAL_ACTIVE (err u404))
(define-constant ERR_NOT_DEPOSITOR (err u405))

(define-constant MINIMUM_DEPOSIT_AMOUNT u50000)
(define-constant DEPOSIT_LOCK_PERIOD u144)

(define-data-var treasury-balance uint u0)
(define-data-var total-deposits-made uint u0)
(define-data-var total-deposits-returned uint u0)
(define-data-var total-deposits-forfeited uint u0)

(define-map proposal-deposits
  uint
  {
    depositor: principal,
    amount: uint,
    deposit-block: uint,
    status: (string-ascii 20),
    refund-eligible: bool
  }
)

(define-map depositor-history
  principal
  {
    total-deposited: uint,
    successful-proposals: uint,
    failed-proposals: uint,
    deposits-returned: uint,
    deposits-forfeited: uint
  }
)

(define-public (create-proposal-deposit (proposal-id uint) (deposit-amount uint))
  (let
    (
      (depositor tx-sender)
      (existing-deposit (map-get? proposal-deposits proposal-id))
    )
    (asserts! (is-none existing-deposit) ERR_ALREADY_DEPOSITED)
    (asserts! (>= deposit-amount MINIMUM_DEPOSIT_AMOUNT) ERR_INSUFFICIENT_DEPOSIT)
    
    (try! (stx-transfer? deposit-amount depositor (as-contract tx-sender)))
    
    (begin
      (map-set proposal-deposits proposal-id
        {
          depositor: depositor,
          amount: deposit-amount,
          deposit-block: stacks-block-height,
          status: "locked",
          refund-eligible: false
        }
      )
      (update-depositor-stats depositor deposit-amount u0 u0 u0)
      (var-set total-deposits-made (+ (var-get total-deposits-made) deposit-amount))
      (ok true)
    )
  )
)

(define-public (return-deposit-on-approval (proposal-id uint))
  (let
    (
      (deposit-data (unwrap! (map-get? proposal-deposits proposal-id) ERR_DEPOSIT_NOT_FOUND))
      (deposit-amount (get amount deposit-data))
      (depositor (get depositor deposit-data))
    )
    (asserts! (is-eq (get status deposit-data) "locked") ERR_DEPOSIT_LOCKED)
    
    (try! (as-contract (stx-transfer? deposit-amount tx-sender depositor)))
    
    (map-set proposal-deposits proposal-id
      (merge deposit-data { status: "returned", refund-eligible: false })
    )
    
    (update-depositor-stats depositor u0 u1 deposit-amount u0)
    (var-set total-deposits-returned (+ (var-get total-deposits-returned) deposit-amount))
    (ok deposit-amount)
  )
)

(define-public (forfeit-deposit-on-rejection (proposal-id uint))
  (let
    (
      (deposit-data (unwrap! (map-get? proposal-deposits proposal-id) ERR_DEPOSIT_NOT_FOUND))
      (deposit-amount (get amount deposit-data))
      (depositor (get depositor deposit-data))
    )
    (asserts! (is-eq (get status deposit-data) "locked") ERR_DEPOSIT_LOCKED)
    
    (map-set proposal-deposits proposal-id
      (merge deposit-data { status: "forfeited", refund-eligible: false })
    )
    
    (update-depositor-stats depositor u0 u0 u0 deposit-amount)
    (var-set treasury-balance (+ (var-get treasury-balance) deposit-amount))
    (var-set total-deposits-forfeited (+ (var-get total-deposits-forfeited) deposit-amount))
    (ok deposit-amount)
  )
)

(define-private (update-depositor-stats 
  (depositor principal) 
  (deposited uint) 
  (successful uint) 
  (returned uint) 
  (forfeited uint)
)
  (let
    (
      (current-stats (default-to
        { total-deposited: u0, successful-proposals: u0, failed-proposals: u0, 
          deposits-returned: u0, deposits-forfeited: u0 }
        (map-get? depositor-history depositor)
      ))
    )
    (map-set depositor-history depositor
      {
        total-deposited: (+ (get total-deposited current-stats) deposited),
        successful-proposals: (+ (get successful-proposals current-stats) successful),
        failed-proposals: (+ (get failed-proposals current-stats) (if (> forfeited u0) u1 u0)),
        deposits-returned: (+ (get deposits-returned current-stats) returned),
        deposits-forfeited: (+ (get deposits-forfeited current-stats) forfeited)
      }
    )
    true
  )
)

(define-read-only (get-deposit-info (proposal-id uint))
  (map-get? proposal-deposits proposal-id)
)

(define-read-only (get-depositor-history (depositor principal))
  (map-get? depositor-history depositor)
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-deposit-statistics)
  {
    total-deposits-made: (var-get total-deposits-made),
    total-deposits-returned: (var-get total-deposits-returned),
    total-deposits-forfeited: (var-get total-deposits-forfeited),
    treasury-balance: (var-get treasury-balance),
    minimum-deposit: MINIMUM_DEPOSIT_AMOUNT
  }
)

(define-read-only (get-depositor-success-rate (depositor principal))
  (let
    (
      (stats (default-to
        { total-deposited: u0, successful-proposals: u0, failed-proposals: u0, 
          deposits-returned: u0, deposits-forfeited: u0 }
        (map-get? depositor-history depositor)
      ))
      (total-proposals (+ (get successful-proposals stats) (get failed-proposals stats)))
    )
    (if (> total-proposals u0)
      (/ (* (get successful-proposals stats) u100) total-proposals)
      u0
    )
  )
)