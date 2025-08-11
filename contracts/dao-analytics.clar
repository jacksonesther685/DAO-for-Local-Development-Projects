(define-constant ERR_NOT_FOUND (err u200))
(define-constant ERR_INVALID_PERIOD (err u201))

(define-data-var total-proposals uint u0)
(define-data-var total-votes uint u0)
(define-data-var total-funds-allocated uint u0)
(define-data-var total-funds-released uint u0)
(define-data-var total-citizens uint u0)

(define-map monthly-metrics
  uint
  {
    proposals-created: uint,
    votes-cast: uint,
    funds-allocated: uint,
    funds-released: uint,
    active-citizens: uint,
    approval-rate: uint
  }
)

(define-map project-performance
  uint
  {
    completion-rate: uint,
    budget-efficiency: uint,
    timeline-adherence: uint,
    milestone-count: uint,
    verified-milestones: uint
  }
)

(define-map citizen-activity
  principal
  {
    participation-score: uint,
    voting-frequency: uint,
    proposal-success-rate: uint,
    last-activity-block: uint
  }
)

(define-public (record-proposal-creation (proposal-id uint) (amount uint))
  (let
    (
      (current-month (/ stacks-block-height u4320))
      (monthly-data (default-to 
        { proposals-created: u0, votes-cast: u0, funds-allocated: u0, funds-released: u0, active-citizens: u0, approval-rate: u0 }
        (map-get? monthly-metrics current-month)
      ))
    )
    (var-set total-proposals (+ (var-get total-proposals) u1))
    (var-set total-funds-allocated (+ (var-get total-funds-allocated) amount))
    (map-set monthly-metrics current-month
      (merge monthly-data 
        { 
          proposals-created: (+ (get proposals-created monthly-data) u1),
          funds-allocated: (+ (get funds-allocated monthly-data) amount)
        }
      )
    )
    (ok true)
  )
)

(define-public (record-vote (voter principal) (proposal-id uint))
  (let
    (
      (current-month (/ stacks-block-height u4320))
      (monthly-data (default-to 
        { proposals-created: u0, votes-cast: u0, funds-allocated: u0, funds-released: u0, active-citizens: u0, approval-rate: u0 }
        (map-get? monthly-metrics current-month)
      ))
      (citizen-data (default-to
        { participation-score: u0, voting-frequency: u0, proposal-success-rate: u0, last-activity-block: u0 }
        (map-get? citizen-activity voter)
      ))
    )
    (var-set total-votes (+ (var-get total-votes) u1))
    (map-set monthly-metrics current-month
      (merge monthly-data { votes-cast: (+ (get votes-cast monthly-data) u1) })
    )
    (map-set citizen-activity voter
      (merge citizen-data 
        {
          voting-frequency: (+ (get voting-frequency citizen-data) u1),
          participation-score: (+ (get participation-score citizen-data) u10),
          last-activity-block: stacks-block-height
        }
      )
    )
    (ok true)
  )
)

(define-public (record-funds-release (amount uint) (project-id uint))
  (let
    (
      (current-month (/ stacks-block-height u4320))
      (monthly-data (default-to 
        { proposals-created: u0, votes-cast: u0, funds-allocated: u0, funds-released: u0, active-citizens: u0, approval-rate: u0 }
        (map-get? monthly-metrics current-month)
      ))
    )
    (var-set total-funds-released (+ (var-get total-funds-released) amount))
    (map-set monthly-metrics current-month
      (merge monthly-data { funds-released: (+ (get funds-released monthly-data) amount) })
    )
    (ok true)
  )
)

(define-public (update-project-performance (project-id uint) (milestones-total uint) (milestones-verified uint))
  (let
    (
      (completion-rate (if (> milestones-total u0) (/ (* milestones-verified u100) milestones-total) u0))
      (performance-data (default-to
        { completion-rate: u0, budget-efficiency: u100, timeline-adherence: u100, milestone-count: u0, verified-milestones: u0 }
        (map-get? project-performance project-id)
      ))
    )
    (map-set project-performance project-id
      (merge performance-data
        {
          completion-rate: completion-rate,
          milestone-count: milestones-total,
          verified-milestones: milestones-verified
        }
      )
    )
    (ok true)
  )
)

(define-read-only (get-governance-overview)
  {
    total-proposals: (var-get total-proposals),
    total-votes: (var-get total-votes),
    total-citizens: (var-get total-citizens),
    total-funds-allocated: (var-get total-funds-allocated),
    total-funds-released: (var-get total-funds-released),
    fund-utilization-rate: (if (> (var-get total-funds-allocated) u0) 
      (/ (* (var-get total-funds-released) u100) (var-get total-funds-allocated)) u0),
    average-votes-per-proposal: (if (> (var-get total-proposals) u0) 
      (/ (var-get total-votes) (var-get total-proposals)) u0)
  }
)

(define-read-only (get-monthly-metrics (month uint))
  (map-get? monthly-metrics month)
)

(define-read-only (get-project-performance (project-id uint))
  (map-get? project-performance project-id)
)

(define-read-only (get-citizen-activity (citizen principal))
  (map-get? citizen-activity citizen)
)

(define-read-only (get-engagement-trends)
  (let
    (
      (current-month (/ stacks-block-height u4320))
      (current-data (default-to 
        { proposals-created: u0, votes-cast: u0, funds-allocated: u0, funds-released: u0, active-citizens: u0, approval-rate: u0 }
        (map-get? monthly-metrics current-month)
      ))
      (previous-data (default-to 
        { proposals-created: u0, votes-cast: u0, funds-allocated: u0, funds-released: u0, active-citizens: u0, approval-rate: u0 }
        (map-get? monthly-metrics (- current-month u1))
      ))
    )
    {
      current-month-proposals: (get proposals-created current-data),
      previous-month-proposals: (get proposals-created previous-data),
      current-month-votes: (get votes-cast current-data),
      previous-month-votes: (get votes-cast previous-data),
      participation-trend: (if (> (get votes-cast current-data) (get votes-cast previous-data)) "increasing" "decreasing")
    }
  )
)
