;; Logistics Delay Payouts Contract
;; Manages policy administration and executes automated payouts
;; Calculates payout amounts based on flood severity and transit delays
;; Handles premium collection and fund management

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-policy-not-found (err u301))
(define-constant err-insufficient-funds (err u302))
(define-constant err-policy-expired (err u303))
(define-constant err-policy-inactive (err u304))
(define-constant err-invalid-premium (err u305))
(define-constant err-claim-already-processed (err u306))
(define-constant err-invalid-severity (err u307))
(define-constant err-policy-exists (err u308))
(define-constant err-transfer-failed (err u309))

;; Data Variables
(define-data-var policy-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-payouts-made uint u0)
(define-data-var contract-balance uint u0)

;; Data Maps
(define-map policies
  { policy-id: uint }
  {
    holder: principal,
    route-or-facility: (string-ascii 128),
    coverage-amount: uint,
    premium-paid: uint,
    start-date: uint,
    end-date: uint,
    active: bool,
    claims-filed: uint,
    total-payout: uint
  }
)

(define-map policy-holder-index
  { holder: principal, index: uint }
  { policy-id: uint }
)

(define-map holder-policy-count
  { holder: principal }
  { count: uint }
)

(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    flood-event-id: uint,
    delay-hours: uint,
    severity-level: uint,
    claim-timestamp: uint,
    processed: bool,
    approved: bool,
    payout-amount: uint
  }
)

(define-map payout-rates
  { severity-level: uint }
  { rate-per-hour: uint, max-payout-percentage: uint }
)

;; Initialization - Set default payout rates
(map-set payout-rates { severity-level: u1 } { rate-per-hour: u10, max-payout-percentage: u20 })
(map-set payout-rates { severity-level: u2 } { rate-per-hour: u20, max-payout-percentage: u40 })
(map-set payout-rates { severity-level: u3 } { rate-per-hour: u35, max-payout-percentage: u60 })
(map-set payout-rates { severity-level: u4 } { rate-per-hour: u50, max-payout-percentage: u80 })
(map-set payout-rates { severity-level: u5 } { rate-per-hour: u75, max-payout-percentage: u100 })

;; Policy Management Functions
(define-public (create-policy
  (route-or-facility (string-ascii 128))
  (coverage-amount uint)
  (premium-amount uint)
  (duration-days uint)
  )
  (let
    (
      (policy-id (var-get policy-counter))
      (holder-count (default-to { count: u0 } (map-get? holder-policy-count { holder: tx-sender })))
      (holder-index (get count holder-count))
      (start-date burn-block-height)
      (end-date (+ burn-block-height (* duration-days u144)))
    )
    (asserts! (> coverage-amount u0) err-invalid-premium)
    (asserts! (> premium-amount u0) err-invalid-premium)
    (asserts! (>= premium-amount (/ coverage-amount u100)) err-invalid-premium)
    
    ;; Transfer premium to contract
    (unwrap! (stx-transfer? premium-amount tx-sender (as-contract tx-sender)) err-transfer-failed)
    
    ;; Create policy
    (map-set policies { policy-id: policy-id } {
      holder: tx-sender,
      route-or-facility: route-or-facility,
      coverage-amount: coverage-amount,
      premium-paid: premium-amount,
      start-date: start-date,
      end-date: end-date,
      active: true,
      claims-filed: u0,
      total-payout: u0
    })
    
    ;; Index policy by holder
    (map-set policy-holder-index { holder: tx-sender, index: holder-index } { policy-id: policy-id })
    (map-set holder-policy-count { holder: tx-sender } { count: (+ holder-index u1) })
    
    ;; Update counters
    (var-set policy-counter (+ policy-id u1))
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium-amount))
    (var-set contract-balance (+ (var-get contract-balance) premium-amount))
    
    (ok policy-id)
  )
)

(define-public (deactivate-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get holder policy))) err-owner-only)
    (map-set policies { policy-id: policy-id }
      (merge policy { active: false })
    )
    (ok true)
  )
)

;; Claims Processing
(define-public (file-claim
  (policy-id uint)
  (flood-event-id uint)
  (delay-hours uint)
  (severity-level uint)
  )
  (let
    (
      (claim-id (var-get claim-counter))
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
      (current-height burn-block-height)
    )
    (asserts! (is-eq tx-sender (get holder policy)) err-owner-only)
    (asserts! (get active policy) err-policy-inactive)
    (asserts! (<= current-height (get end-date policy)) err-policy-expired)
    (asserts! (and (>= severity-level u1) (<= severity-level u5)) err-invalid-severity)
    
    ;; Create claim
    (map-set claims { claim-id: claim-id } {
      policy-id: policy-id,
      claimant: tx-sender,
      flood-event-id: flood-event-id,
      delay-hours: delay-hours,
      severity-level: severity-level,
      claim-timestamp: current-height,
      processed: false,
      approved: false,
      payout-amount: u0
    })
    
    ;; Update policy claims count
    (map-set policies { policy-id: policy-id }
      (merge policy { claims-filed: (+ (get claims-filed policy) u1) })
    )
    
    (var-set claim-counter (+ claim-id u1))
    
    (ok claim-id)
  )
)

(define-public (process-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-policy-not-found))
      (policy (unwrap! (map-get? policies { policy-id: (get policy-id claim) }) err-policy-not-found))
      (payout-rate (unwrap! (map-get? payout-rates { severity-level: (get severity-level claim) })
        err-invalid-severity))
      (calculated-payout (calculate-payout
        (get coverage-amount policy)
        (get delay-hours claim)
        (get rate-per-hour payout-rate)
        (get max-payout-percentage payout-rate)
      ))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get processed claim)) err-claim-already-processed)
    (asserts! (>= (var-get contract-balance) calculated-payout) err-insufficient-funds)
    
    ;; Execute payout
    (unwrap! (as-contract (stx-transfer? calculated-payout tx-sender (get claimant claim)))
      err-transfer-failed)
    
    ;; Update claim
    (map-set claims { claim-id: claim-id }
      (merge claim {
        processed: true,
        approved: true,
        payout-amount: calculated-payout
      })
    )
    
    ;; Update policy
    (map-set policies { policy-id: (get policy-id claim) }
      (merge policy {
        total-payout: (+ (get total-payout policy) calculated-payout)
      })
    )
    
    ;; Update contract state
    (var-set total-payouts-made (+ (var-get total-payouts-made) calculated-payout))
    (var-set contract-balance (- (var-get contract-balance) calculated-payout))
    
    (ok calculated-payout)
  )
)

;; Private helper function to calculate payout
(define-private (calculate-payout
  (coverage-amount uint)
  (delay-hours uint)
  (rate-per-hour uint)
  (max-payout-percentage uint)
  )
  (let
    (
      (calculated (* delay-hours (/ (* coverage-amount rate-per-hour) u10000)))
      (max-payout (/ (* coverage-amount max-payout-percentage) u100))
    )
    (if (<= calculated max-payout)
      calculated
      max-payout
    )
  )
)

;; Administrative Functions
(define-public (update-payout-rate
  (severity-level uint)
  (rate-per-hour uint)
  (max-payout-percentage uint)
  )
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= severity-level u1) (<= severity-level u5)) err-invalid-severity)
    (map-set payout-rates { severity-level: severity-level } {
      rate-per-hour: rate-per-hour,
      max-payout-percentage: max-payout-percentage
    })
    (ok true)
  )
)

(define-public (fund-contract (amount uint))
  (begin
    (unwrap! (stx-transfer? amount tx-sender (as-contract tx-sender)) err-transfer-failed)
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-holder-policy (holder principal) (index uint))
  (map-get? policy-holder-index { holder: holder, index: index })
)

(define-read-only (get-holder-policy-count (holder principal))
  (default-to { count: u0 } (map-get? holder-policy-count { holder: holder }))
)

(define-read-only (get-payout-rate (severity-level uint))
  (map-get? payout-rates { severity-level: severity-level })
)

(define-read-only (get-contract-stats)
  (ok {
    total-policies: (var-get policy-counter),
    total-claims: (var-get claim-counter),
    total-premiums: (var-get total-premiums-collected),
    total-payouts: (var-get total-payouts-made),
    contract-balance: (var-get contract-balance)
  })
)

(define-read-only (estimate-payout
  (coverage-amount uint)
  (delay-hours uint)
  (severity-level uint)
  )
  (match (map-get? payout-rates { severity-level: severity-level })
    rate (ok (calculate-payout
      coverage-amount
      delay-hours
      (get rate-per-hour rate)
      (get max-payout-percentage rate)
    ))
    (err err-invalid-severity)
  )
)

