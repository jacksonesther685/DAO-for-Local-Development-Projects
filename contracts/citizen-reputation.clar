(define-constant ERR_INSUFFICIENT_REPUTATION (err u110))
(define-constant ERR_REPUTATION_OVERFLOW (err u111))
(define-constant REPUTATION_VOTE_REWARD u5)
(define-constant REPUTATION_VERIFY_REWARD u10)
(define-constant REPUTATION_PROPOSAL_REWARD u15)
(define-constant REPUTATION_PROPOSAL_THRESHOLD u50)
(define-constant REPUTATION_DECAY_RATE u1)
(define-constant REPUTATION_MAX u1000)

(define-map citizen-reputation
  principal
  {
    score: uint,
    last-activity: uint,
    votes-cast: uint,
    verifications: uint,
    proposals-made: uint
  }
)

(define-public (initialize-reputation)
  (let
    (
      (current-rep (default-to 
        { score: u0, last-activity: u0, votes-cast: u0, verifications: u0, proposals-made: u0 }
        (map-get? citizen-reputation tx-sender)
      ))
    )
    (map-set citizen-reputation tx-sender
      (merge current-rep { score: u10, last-activity: stacks-block-height })
    )
    (ok true)
  )
)

(define-public (award-vote-reputation (voter principal))
  (let
    (
      (current-rep (unwrap! (map-get? citizen-reputation voter) ERR_INSUFFICIENT_REPUTATION))
      (new-score (+ (get score current-rep) REPUTATION_VOTE_REWARD))
      (final-score (if (> new-score REPUTATION_MAX) REPUTATION_MAX new-score))
    )
    (map-set citizen-reputation voter
      (merge current-rep 
        { 
          score: final-score,
          last-activity: stacks-block-height,
          votes-cast: (+ (get votes-cast current-rep) u1)
        }
      )
    )
    (ok true)
  )
)

(define-public (award-verification-reputation (verifier principal))
  (let
    (
      (current-rep (unwrap! (map-get? citizen-reputation verifier) ERR_INSUFFICIENT_REPUTATION))
      (new-score (+ (get score current-rep) REPUTATION_VERIFY_REWARD))
      (final-score (if (> new-score REPUTATION_MAX) REPUTATION_MAX new-score))
    )
    (map-set citizen-reputation verifier
      (merge current-rep 
        { 
          score: final-score,
          last-activity: stacks-block-height,
          verifications: (+ (get verifications current-rep) u1)
        }
      )
    )
    (ok true)
  )
)

(define-public (award-proposal-reputation (proposer principal))
  (let
    (
      (current-rep (unwrap! (map-get? citizen-reputation proposer) ERR_INSUFFICIENT_REPUTATION))
      (new-score (+ (get score current-rep) REPUTATION_PROPOSAL_REWARD))
      (final-score (if (> new-score REPUTATION_MAX) REPUTATION_MAX new-score))
    )
    (map-set citizen-reputation proposer
      (merge current-rep 
        { 
          score: final-score,
          last-activity: stacks-block-height,
          proposals-made: (+ (get proposals-made current-rep) u1)
        }
      )
    )
    (ok true)
  )
)

(define-public (decay-reputation (citizen principal))
  (let
    (
      (current-rep (unwrap! (map-get? citizen-reputation citizen) ERR_INSUFFICIENT_REPUTATION))
      (blocks-inactive (- stacks-block-height (get last-activity current-rep)))
      (decay-amount (* (/ blocks-inactive u1000) REPUTATION_DECAY_RATE))
      (new-score (if (> decay-amount (get score current-rep)) u0 (- (get score current-rep) decay-amount)))
    )
    (map-set citizen-reputation citizen
      (merge current-rep { score: new-score })
    )
    (ok new-score)
  )
)

(define-read-only (get-reputation (citizen principal))
  (map-get? citizen-reputation citizen)
)

(define-read-only (get-voting-power (citizen principal))
  (let
    (
      (rep (default-to { score: u0, last-activity: u0, votes-cast: u0, verifications: u0, proposals-made: u0 }
        (map-get? citizen-reputation citizen)))
    )
    (+ u1 (/ (get score rep) u100))
  )
)

(define-read-only (can-create-proposal (citizen principal))
  (let
    (
      (rep (default-to { score: u0, last-activity: u0, votes-cast: u0, verifications: u0, proposals-made: u0 }
        (map-get? citizen-reputation citizen)))
    )
    (>= (get score rep) REPUTATION_PROPOSAL_THRESHOLD)
  )
)

(define-read-only (get-reputation-leaderboard)
  (ok "Reputation leaderboard functionality - integrate with frontend")
)
