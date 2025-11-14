(define-constant ERR_UNAUTHORIZED (err u500))
(define-constant ERR_ALREADY_PAUSED (err u501))
(define-constant ERR_NOT_PAUSED (err u502))
(define-constant ERR_PAUSE_EXPIRED (err u503))
(define-constant ERR_INVALID_DURATION (err u504))
(define-constant ERR_ALREADY_GUARDIAN (err u505))
(define-constant ERR_NOT_GUARDIAN (err u506))
(define-constant ERR_INSUFFICIENT_APPROVALS (err u507))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_PAUSE_DURATION u1440)
(define-constant MIN_GUARDIAN_APPROVALS u2)

(define-data-var paused bool false)
(define-data-var pause-initiated-block uint u0)
(define-data-var pause-expires-block uint u0)
(define-data-var pause-reason (string-ascii 200) "")
(define-data-var guardian-count uint u0)

(define-map guardians principal bool)

(define-map pause-approvals
  uint
  { approver: principal, approval-block: uint }
)

(define-map function-paused
  (string-ascii 50)
  bool
)

(define-map pause-history
  uint
  {
    initiated-by: principal,
    initiated-block: uint,
    expires-block: uint,
    reason: (string-ascii 200),
    active: bool
  }
)

(define-data-var pause-counter uint u0)

(define-public (initialize-guardians (guardian principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? guardians guardian)) ERR_ALREADY_GUARDIAN)
    (map-set guardians guardian true)
    (var-set guardian-count (+ (var-get guardian-count) u1))
    (ok true)
  )
)

(define-public (initiate-emergency-pause (reason (string-ascii 200)) (duration uint))
  (begin
    (asserts! (default-to false (map-get? guardians tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (not (var-get paused)) ERR_ALREADY_PAUSED)
    (asserts! (and (> duration u0) (<= duration MAX_PAUSE_DURATION)) ERR_INVALID_DURATION)
    
    (var-set paused true)
    (var-set pause-initiated-block stacks-block-height)
    (var-set pause-expires-block (+ stacks-block-height duration))
    (var-set pause-reason reason)
    
    (let
      (
        (pause-id (+ (var-get pause-counter) u1))
      )
      (map-set pause-history pause-id
        {
          initiated-by: tx-sender,
          initiated-block: stacks-block-height,
          expires-block: (+ stacks-block-height duration),
          reason: reason,
          active: true
        }
      )
      (var-set pause-counter pause-id)
      (ok pause-id)
    )
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (default-to false (map-get? guardians tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (var-get paused) ERR_NOT_PAUSED)
    
    (var-set paused false)
    (var-set pause-initiated-block u0)
    (var-set pause-expires-block u0)
    (var-set pause-reason "")
    
    (ok true)
  )
)

(define-public (pause-function (function-name (string-ascii 50)))
  (begin
    (asserts! (default-to false (map-get? guardians tx-sender)) ERR_UNAUTHORIZED)
    (map-set function-paused function-name true)
    (ok true)
  )
)

(define-public (unpause-function (function-name (string-ascii 50)))
  (begin
    (asserts! (default-to false (map-get? guardians tx-sender)) ERR_UNAUTHORIZED)
    (map-set function-paused function-name false)
    (ok true)
  )
)

(define-read-only (is-paused)
  (if (var-get paused)
    (if (< stacks-block-height (var-get pause-expires-block))
      true
      false
    )
    false
  )
)

(define-read-only (is-function-paused (function-name (string-ascii 50)))
  (default-to false (map-get? function-paused function-name))
)

(define-read-only (get-pause-status)
  {
    paused: (var-get paused),
    initiated-block: (var-get pause-initiated-block),
    expires-block: (var-get pause-expires-block),
    reason: (var-get pause-reason),
    blocks-remaining: (if (> (var-get pause-expires-block) stacks-block-height)
      (- (var-get pause-expires-block) stacks-block-height) u0)
  }
)

(define-read-only (is-guardian (address principal))
  (default-to false (map-get? guardians address))
)

(define-read-only (get-pause-record (pause-id uint))
  (map-get? pause-history pause-id)
)
