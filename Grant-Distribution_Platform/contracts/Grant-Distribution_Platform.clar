;; Grant Distribution Platform
;; A decentralized platform for managing grants with milestone-based fund distribution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-status (err u106))
(define-constant err-milestone-incomplete (err u107))
(define-constant err-already-completed (err u108))
(define-constant err-invalid-milestone (err u109))
(define-constant err-voting-active (err u110))
(define-constant err-already-voted (err u111))

;; Grant statuses
(define-constant status-pending u1)
(define-constant status-active u2)
(define-constant status-completed u3)
(define-constant status-cancelled u4)

;; Milestone statuses
(define-constant milestone-pending u1)
(define-constant milestone-in-review u2)
(define-constant milestone-approved u3)
(define-constant milestone-rejected u4)

;; Data Variables
(define-data-var grant-nonce uint u0)
(define-data-var total-grants-funded uint u0)
(define-data-var platform-fee-percentage uint u250) ;; 2.5% (in basis points)

;; Data Maps
(define-map grants
  { grant-id: uint }
  {
    recipient: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    total-amount: uint,
    distributed-amount: uint,
    status: uint,
    created-at: uint,
    milestone-count: uint,
    completed-milestones: uint
  }
)

(define-map milestones
  { grant-id: uint, milestone-id: uint }
  {
    description: (string-ascii 300),
    amount: uint,
    status: uint,
    submission-proof: (optional (string-ascii 200)),
    approved-by: (optional principal),
    completed-at: (optional uint)
  }
)

(define-map grant-reviewers
  { grant-id: uint, reviewer: principal }
  { is-reviewer: bool }
)

(define-map milestone-votes
  { grant-id: uint, milestone-id: uint, voter: principal }
  { vote: bool, voted-at: uint }
)

(define-map milestone-vote-counts
  { grant-id: uint, milestone-id: uint }
  { approve-votes: uint, reject-votes: uint, total-reviewers: uint }
)

;; Counter for timestamp simulation (since no block-height)
(define-data-var timestamp-counter uint u0)

;; Helper function to get current timestamp
(define-private (get-timestamp)
  (var-get timestamp-counter)
)

;; Helper function to increment timestamp (for testing/simulation)
(define-public (increment-timestamp (amount uint))
  (begin
    (var-set timestamp-counter (+ (var-get timestamp-counter) amount))
    (ok (var-get timestamp-counter))
  )
)

;; Read-only functions
(define-read-only (get-grant (grant-id uint))
  (map-get? grants { grant-id: grant-id })
)

(define-read-only (get-milestone (grant-id uint) (milestone-id uint))
  (map-get? milestones { grant-id: grant-id, milestone-id: milestone-id })
)

(define-read-only (get-platform-stats)
  {
    total-grants: (var-get grant-nonce),
    total-funded: (var-get total-grants-funded),
    platform-fee: (var-get platform-fee-percentage)
  }
)

(define-read-only (is-reviewer (grant-id uint) (reviewer principal))
  (default-to false 
    (get is-reviewer 
      (map-get? grant-reviewers { grant-id: grant-id, reviewer: reviewer })
    )
  )
)

(define-read-only (get-milestone-votes (grant-id uint) (milestone-id uint))
  (map-get? milestone-vote-counts { grant-id: grant-id, milestone-id: milestone-id })
)

;; Create a new grant
(define-public (create-grant 
  (recipient principal)
  (title (string-ascii 100))
  (description (string-ascii 500))
  (total-amount uint)
  (milestone-count uint)
)
  (let
    (
      (grant-id (+ (var-get grant-nonce) u1))
      (current-time (get-timestamp))
    )
    (asserts! (> total-amount u0) err-invalid-amount)
    (asserts! (> milestone-count u0) err-invalid-milestone)
    (asserts! (<= milestone-count u10) err-invalid-milestone)
    
    ;; Store grant
    (map-set grants
      { grant-id: grant-id }
      {
        recipient: recipient,
        title: title,
        description: description,
        total-amount: total-amount,
        distributed-amount: u0,
        status: status-pending,
        created-at: current-time,
        milestone-count: milestone-count,
        completed-milestones: u0
      }
    )
    
    ;; Update nonce
    (var-set grant-nonce grant-id)
    
    (ok grant-id)
  )
)

;; Fund a grant (activate it)
(define-public (fund-grant (grant-id uint))
  (let
    (
      (grant (unwrap! (map-get? grants { grant-id: grant-id }) err-not-found))
      (amount (get total-amount grant))
    )
    (asserts! (is-eq (get status grant) status-pending) err-invalid-status)
    
    ;; Transfer funds to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update grant status
    (map-set grants
      { grant-id: grant-id }
      (merge grant { status: status-active })
    )
    
    ;; Update stats
    (var-set total-grants-funded (+ (var-get total-grants-funded) u1))
    
    (ok true)
  )
)

;; Add milestone to a grant
(define-public (add-milestone
  (grant-id uint)
  (milestone-id uint)
  (description (string-ascii 300))
  (amount uint)
)
  (let
    (
      (grant (unwrap! (map-get? grants { grant-id: grant-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get recipient grant)) err-unauthorized)
    (asserts! (is-eq (get status grant) status-pending) err-invalid-status)
    (asserts! (<= milestone-id (get milestone-count grant)) err-invalid-milestone)
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Store milestone
    (map-set milestones
      { grant-id: grant-id, milestone-id: milestone-id }
      {
        description: description,
        amount: amount,
        status: milestone-pending,
        submission-proof: none,
        approved-by: none,
        completed-at: none
      }
    )
    
    (ok true)
  )
)

;; Add reviewer to grant
(define-public (add-reviewer (grant-id uint) (reviewer principal))
  (let
    (
      (grant (unwrap! (map-get? grants { grant-id: grant-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set grant-reviewers
      { grant-id: grant-id, reviewer: reviewer }
      { is-reviewer: true }
    )
    
    (ok true)
  )
)

;; Submit milestone completion proof
(define-public (submit-milestone
  (grant-id uint)
  (milestone-id uint)
  (proof (string-ascii 200))
)
  (let
    (
      (grant (unwrap! (map-get? grants { grant-id: grant-id }) err-not-found))
      (milestone (unwrap! (map-get? milestones { grant-id: grant-id, milestone-id: milestone-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get recipient grant)) err-unauthorized)
    (asserts! (is-eq (get status grant) status-active) err-invalid-status)
    (asserts! (is-eq (get status milestone) milestone-pending) err-invalid-status)
    
    ;; Update milestone with proof
    (map-set milestones
      { grant-id: grant-id, milestone-id: milestone-id }
      (merge milestone {
        status: milestone-in-review,
        submission-proof: (some proof)
      })
    )
    
    ;; Initialize vote counts
    (map-set milestone-vote-counts
      { grant-id: grant-id, milestone-id: milestone-id }
      { approve-votes: u0, reject-votes: u0, total-reviewers: u0 }
    )
    
    (ok true)
  )
)

;; Vote on milestone completion
(define-public (vote-on-milestone
  (grant-id uint)
  (milestone-id uint)
  (approve bool)
)
  (let
    (
      (milestone (unwrap! (map-get? milestones { grant-id: grant-id, milestone-id: milestone-id }) err-not-found))
      (vote-counts (unwrap! (map-get? milestone-vote-counts { grant-id: grant-id, milestone-id: milestone-id }) err-not-found))
      (current-time (get-timestamp))
    )
    (asserts! (is-reviewer grant-id tx-sender) err-unauthorized)
    (asserts! (is-eq (get status milestone) milestone-in-review) err-invalid-status)
    
    ;; Check if already voted
    (asserts! (is-none (map-get? milestone-votes { grant-id: grant-id, milestone-id: milestone-id, voter: tx-sender }))
      err-already-voted)
    
    ;; Record vote
    (map-set milestone-votes
      { grant-id: grant-id, milestone-id: milestone-id, voter: tx-sender }
      { vote: approve, voted-at: current-time }
    )
    
    ;; Update vote counts
    (map-set milestone-vote-counts
      { grant-id: grant-id, milestone-id: milestone-id }
      {
        approve-votes: (if approve (+ (get approve-votes vote-counts) u1) (get approve-votes vote-counts)),
        reject-votes: (if approve (get reject-votes vote-counts) (+ (get reject-votes vote-counts) u1)),
        total-reviewers: (+ (get total-reviewers vote-counts) u1)
      }
    )
    
    (ok true)
  )
)

;; Finalize milestone voting and distribute funds if approved
(define-public (finalize-milestone (grant-id uint) (milestone-id uint))
  (let
    (
      (grant (unwrap! (map-get? grants { grant-id: grant-id }) err-not-found))
      (milestone (unwrap! (map-get? milestones { grant-id: grant-id, milestone-id: milestone-id }) err-not-found))
      (vote-counts (unwrap! (map-get? milestone-vote-counts { grant-id: grant-id, milestone-id: milestone-id }) err-not-found))
      (current-time (get-timestamp))
      (milestone-amount (get amount milestone))
      (platform-fee (/ (* milestone-amount (var-get platform-fee-percentage)) u10000))
      (recipient-amount (- milestone-amount platform-fee))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status milestone) milestone-in-review) err-invalid-status)
    (asserts! (> (get total-reviewers vote-counts) u0) err-voting-active)
    
    ;; Check if approved (simple majority)
    (if (> (get approve-votes vote-counts) (get reject-votes vote-counts))
      (begin
        ;; Approve and distribute funds
        (try! (as-contract (stx-transfer? recipient-amount tx-sender (get recipient grant))))
        (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
        
        ;; Update milestone
        (map-set milestones
          { grant-id: grant-id, milestone-id: milestone-id }
          (merge milestone {
            status: milestone-approved,
            approved-by: (some tx-sender),
            completed-at: (some current-time)
          })
        )
        
        ;; Update grant
        (map-set grants
          { grant-id: grant-id }
          (merge grant {
            distributed-amount: (+ (get distributed-amount grant) milestone-amount),
            completed-milestones: (+ (get completed-milestones grant) u1),
            status: (if (is-eq (+ (get completed-milestones grant) u1) (get milestone-count grant))
                      status-completed
                      (get status grant))
          })
        )
        
        (ok true)
      )
      (begin
        ;; Reject milestone
        (map-set milestones
          { grant-id: grant-id, milestone-id: milestone-id }
          (merge milestone { status: milestone-rejected })
        )
        (ok false)
      )
    )
  )
)

;; Cancel grant and refund
(define-public (cancel-grant (grant-id uint))
  (let
    (
      (grant (unwrap! (map-get? grants { grant-id: grant-id }) err-not-found))
      (refund-amount (- (get total-amount grant) (get distributed-amount grant)))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status grant) status-active) err-invalid-status)
    
    ;; Refund remaining funds
    (if (> refund-amount u0)
      (try! (as-contract (stx-transfer? refund-amount tx-sender contract-owner)))
      true
    )
    
    ;; Update grant status
    (map-set grants
      { grant-id: grant-id }
      (merge grant { status: status-cancelled })
    )
    
    (ok true)
  )
)

;; Update platform fee (owner only)
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-amount) ;; Max 10%
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)