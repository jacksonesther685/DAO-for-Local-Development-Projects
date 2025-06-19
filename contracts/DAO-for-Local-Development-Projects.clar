(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_VOTED (err u102))
(define-constant ERR_VOTING_ENDED (err u103))
(define-constant ERR_VOTING_ACTIVE (err u104))
(define-constant ERR_INSUFFICIENT_FUNDS (err u105))
(define-constant ERR_INVALID_MILESTONE (err u106))
(define-constant ERR_MILESTONE_NOT_VERIFIED (err u107))
(define-constant ERR_ALREADY_VERIFIED (err u108))
(define-constant ERR_NOT_CONTRACTOR (err u109))

(define-data-var proposal-counter uint u0)
(define-data-var milestone-counter uint u0)

(define-map proposals
  uint
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    contractor: principal,
    total-budget: uint,
    votes-for: uint,
    votes-against: uint,
    voting-end-block: uint,
    status: (string-ascii 20),
    funds-released: uint
  }
)

(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool }
)

(define-map milestones
  uint
  {
    proposal-id: uint,
    description: (string-ascii 200),
    amount: uint,
    verified: bool,
    verifier: (optional principal),
    verification-block: (optional uint)
  }
)

(define-map proposal-milestones
  uint
  (list 10 uint)
)

(define-map citizens principal bool)

(define-public (register-citizen)
  (begin
    (map-set citizens tx-sender true)
    (ok true)
  )
)

(define-public (create-proposal 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (contractor principal)
  (total-budget uint)
  (voting-blocks uint)
)
  (let
    (
      (proposal-id (+ (var-get proposal-counter) u1))
      (voting-end (+ stacks-block-height voting-blocks))
    )
    (asserts! (default-to false (map-get? citizens tx-sender)) ERR_NOT_AUTHORIZED)
    (map-set proposals proposal-id
      {
        title: title,
        description: description,
        contractor: contractor,
        total-budget: total-budget,
        votes-for: u0,
        votes-against: u0,
        voting-end-block: voting-end,
        status: "voting",
        funds-released: u0
      }
    )
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (voter-key { proposal-id: proposal-id, voter: tx-sender })
    )
    (asserts! (default-to false (map-get? citizens tx-sender)) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? votes voter-key)) ERR_ALREADY_VOTED)
    (asserts! (< stacks-block-height (get voting-end-block proposal)) ERR_VOTING_ENDED)
    
    (map-set votes voter-key { vote: vote-for })
    
    (if vote-for
      (map-set proposals proposal-id
        (merge proposal { votes-for: (+ (get votes-for proposal) u1) })
      )
      (map-set proposals proposal-id
        (merge proposal { votes-against: (+ (get votes-against proposal) u1) })
      )
    )
    (ok true)
  )
)

(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (>= stacks-block-height (get voting-end-block proposal)) ERR_VOTING_ACTIVE)
    (asserts! (is-eq (get status proposal) "voting") ERR_VOTING_ENDED)
    
    (if (> (get votes-for proposal) (get votes-against proposal))
      (map-set proposals proposal-id
        (merge proposal { status: "approved" })
      )
      (map-set proposals proposal-id
        (merge proposal { status: "rejected" })
      )
    )
    (ok true)
  )
)

(define-public (add-milestone 
  (proposal-id uint)
  (description (string-ascii 200))
  (amount uint)
)
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (milestone-id (+ (var-get milestone-counter) u1))
      (current-milestones (default-to (list) (map-get? proposal-milestones proposal-id)))
    )
    (asserts! (is-eq tx-sender (get contractor proposal)) ERR_NOT_CONTRACTOR)
    (asserts! (is-eq (get status proposal) "approved") ERR_NOT_AUTHORIZED)
    
    (map-set milestones milestone-id
      {
        proposal-id: proposal-id,
        description: description,
        amount: amount,
        verified: false,
        verifier: none,
        verification-block: none
      }
    )
    
    (map-set proposal-milestones proposal-id
      (unwrap! (as-max-len? (append current-milestones milestone-id) u10) ERR_INVALID_MILESTONE)
    )
    
    (var-set milestone-counter milestone-id)
    (ok milestone-id)
  )
)

(define-public (verify-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones milestone-id) ERR_INVALID_MILESTONE))
    )
    (asserts! (default-to false (map-get? citizens tx-sender)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get verified milestone)) ERR_ALREADY_VERIFIED)
    
    (map-set milestones milestone-id
      (merge milestone 
        {
          verified: true,
          verifier: (some tx-sender),
          verification-block: (some stacks-block-height)
        }
      )
    )
    (ok true)
  )
)

(define-public (release-milestone-funds (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones milestone-id) ERR_INVALID_MILESTONE))
      (proposal (unwrap! (map-get? proposals (get proposal-id milestone)) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (get verified milestone) ERR_MILESTONE_NOT_VERIFIED)
    (asserts! (>= (stx-get-balance (as-contract tx-sender)) (get amount milestone)) ERR_INSUFFICIENT_FUNDS)
    
    (try! (as-contract (stx-transfer? (get amount milestone) tx-sender (get contractor proposal))))
    
    (map-set proposals (get proposal-id milestone)
      (merge proposal 
        { funds-released: (+ (get funds-released proposal) (get amount milestone)) }
      )
    )
    (ok true)
  )
)

(define-public (fund-contract (amount uint))
  (stx-transfer? amount tx-sender (as-contract tx-sender))
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-milestone (milestone-id uint))
  (map-get? milestones milestone-id)
)

(define-read-only (get-proposal-milestones (proposal-id uint))
  (map-get? proposal-milestones proposal-id)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (is-citizen (address principal))
  (default-to false (map-get? citizens address))
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

(define-read-only (get-milestone-count)
  (var-get milestone-counter)
)
