;; Smoke Event Payouts Contract
;; Manages policy lifecycle and triggers automated payouts based on sustained
;; PM2.5 exceedance with wildfire plume attribution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u400))
(define-constant err-unauthorized (err u401))
(define-constant err-invalid-data (err u402))
(define-constant err-policy-not-found (err u403))
(define-constant err-policy-expired (err u404))
(define-constant err-policy-inactive (err u405))
(define-constant err-insufficient-funds (err u406))
(define-constant err-trigger-not-met (err u407))
(define-constant err-already-paid (err u408))

;; Policy status constants
(define-constant status-active u1)
(define-constant status-triggered u2)
(define-constant status-paid u3)
(define-constant status-expired u4)
(define-constant status-cancelled u5)

;; Payout tier constants (based on severity and duration)
(define-constant tier-basic u1)       ;; 3-6 hours unhealthy
(define-constant tier-moderate u2)    ;; 6-12 hours unhealthy
(define-constant tier-severe u3)      ;; 12-24 hours unhealthy
(define-constant tier-extreme u4)     ;; 24+ hours or very unhealthy

;; Minimum thresholds
(define-constant min-pm25-threshold u355)         ;; 35.5 ug/m3
(define-constant min-attribution-percent u70)     ;; 70% wildfire source
(define-constant min-duration-hours u3)           ;; 3 hours
(define-constant max-payout-per-policy u10000000) ;; 10,000 STX

;; Data Variables
(define-data-var policy-count uint u0)
(define-data-var total-payouts uint u0)
(define-data-var contract-balance uint u0)
(define-data-var payout-processor principal tx-sender)

;; Policy Structure
(define-map policies
  { policy-id: uint }
  {
    holder: principal,
    location-id: uint,
    coverage-amount: uint,       ;; Maximum payout in microSTX
    premium-paid: uint,
    start-block: uint,
    end-block: uint,
    status: uint,
    pm25-threshold: uint,        ;; Trigger threshold
    min-duration: uint,          ;; Hours
    min-attribution: uint,       ;; Percentage
    created-at: uint
  }
)

;; Event Tracking
(define-map smoke-events
  { event-id: uint }
  {
    location-id: uint,
    start-block: uint,
    end-block: uint,
    peak-pm25: uint,
    average-pm25: uint,
    duration-hours: uint,
    wildfire-attribution: uint,
    affected-population: uint
  }
)

;; Payout History
(define-map payouts
  { payout-id: uint }
  {
    policy-id: uint,
    event-id: uint,
    amount: uint,
    tier: uint,
    recipient: principal,
    paid-at: uint,
    pm25-level: uint,
    duration-hours: uint
  }
)

;; Policy to Event mapping (for trigger evaluation)
(define-map policy-events
  { policy-id: uint, event-id: uint }
  { triggered: bool, evaluated-at: uint }
)

;; Payout tier configuration
(define-map payout-tiers
  { tier: uint }
  {
    multiplier: uint,            ;; Percentage of coverage * 100
    min-duration: uint,
    min-pm25: uint,
    description: (string-ascii 50)
  }
)

;; Authorization
(define-map authorized-processors
  { processor: principal }
  { authorized: bool }
)

;; Read-only functions

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-smoke-event (event-id uint))
  (map-get? smoke-events { event-id: event-id })
)

(define-read-only (get-payout (payout-id uint))
  (map-get? payouts { payout-id: payout-id })
)

(define-read-only (get-policy-event-status (policy-id uint) (event-id uint))
  (map-get? policy-events { policy-id: policy-id, event-id: event-id })
)

(define-read-only (get-payout-tier (tier uint))
  (map-get? payout-tiers { tier: tier })
)

(define-read-only (is-processor-authorized (processor principal))
  (default-to 
    false
    (get authorized (map-get? authorized-processors { processor: processor }))
  )
)

(define-read-only (get-policy-count)
  (var-get policy-count)
)

(define-read-only (get-total-payouts)
  (var-get total-payouts)
)

(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

(define-read-only (is-policy-active (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data
      (and 
        (is-eq (get status policy-data) status-active)
        (>= stacks-block-height (get start-block policy-data))
        (<= stacks-block-height (get end-block policy-data))
      )
    false
  )
)

;; Public functions

(define-public (create-policy
    (location-id uint)
    (coverage-amount uint)
    (premium-amount uint)
    (duration-blocks uint)
    (pm25-threshold uint)
    (min-duration uint)
    (min-attribution uint)
  )
  (let
    (
      (new-policy-id (+ (var-get policy-count) u1))
    )
    (begin
      (asserts! (<= coverage-amount max-payout-per-policy) err-invalid-data)
      (asserts! (>= pm25-threshold min-pm25-threshold) err-invalid-data)
      (asserts! (>= min-attribution min-attribution-percent) err-invalid-data)
      (asserts! (>= min-duration min-duration-hours) err-invalid-data)
      
      ;; Transfer premium to contract
      (try! (stx-transfer? premium-amount tx-sender (as-contract tx-sender)))
      
      (map-set policies
        { policy-id: new-policy-id }
        {
          holder: tx-sender,
          location-id: location-id,
          coverage-amount: coverage-amount,
          premium-paid: premium-amount,
          start-block: stacks-block-height,
          end-block: (+ stacks-block-height duration-blocks),
          status: status-active,
          pm25-threshold: pm25-threshold,
          min-duration: min-duration,
          min-attribution: min-attribution,
          created-at: stacks-block-height
        }
      )
      
      (var-set policy-count new-policy-id)
      (var-set contract-balance (+ (var-get contract-balance) premium-amount))
      (ok new-policy-id)
    )
  )
)

(define-public (register-smoke-event
    (event-id uint)
    (location-id uint)
    (start-block uint)
    (end-block uint)
    (peak-pm25 uint)
    (average-pm25 uint)
    (duration-hours uint)
    (wildfire-attribution uint)
    (affected-population uint)
  )
  (begin
    (asserts! (is-processor-authorized tx-sender) err-unauthorized)
    (asserts! (< start-block end-block) err-invalid-data)
    (asserts! (<= wildfire-attribution u100) err-invalid-data)
    
    (map-set smoke-events
      { event-id: event-id }
      {
        location-id: location-id,
        start-block: start-block,
        end-block: end-block,
        peak-pm25: peak-pm25,
        average-pm25: average-pm25,
        duration-hours: duration-hours,
        wildfire-attribution: wildfire-attribution,
        affected-population: affected-population
      }
    )
    (ok true)
  )
)

(define-public (evaluate-trigger
    (policy-id uint)
    (event-id uint)
  )
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
      (event (unwrap! (map-get? smoke-events { event-id: event-id }) err-invalid-data))
      (meets-pm25 (>= (get average-pm25 event) (get pm25-threshold policy)))
      (meets-duration (>= (get duration-hours event) (get min-duration policy)))
      (meets-attribution (>= (get wildfire-attribution event) (get min-attribution policy)))
      (location-match (is-eq (get location-id event) (get location-id policy)))
      (trigger-met (and meets-pm25 (and meets-duration (and meets-attribution location-match))))
    )
    (begin
      (asserts! (is-processor-authorized tx-sender) err-unauthorized)
      (asserts! (is-policy-active policy-id) err-policy-inactive)
      
      (map-set policy-events
        { policy-id: policy-id, event-id: event-id }
        { triggered: trigger-met, evaluated-at: stacks-block-height }
      )
      
      (if trigger-met
        (begin
          (map-set policies
            { policy-id: policy-id }
            (merge policy { status: status-triggered })
          )
          (ok trigger-met)
        )
        (ok false)
      )
    )
  )
)

(define-public (execute-payout
    (policy-id uint)
    (event-id uint)
  )
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
      (event (unwrap! (map-get? smoke-events { event-id: event-id }) err-invalid-data))
      (policy-event (unwrap! (map-get? policy-events { policy-id: policy-id, event-id: event-id }) err-trigger-not-met))
      (payout-tier (calculate-payout-tier (get duration-hours event) (get average-pm25 event)))
      (tier-config (unwrap! (map-get? payout-tiers { tier: payout-tier }) err-invalid-data))
      (payout-amount (/ (* (get coverage-amount policy) (get multiplier tier-config)) u10000))
      (new-payout-id (+ (var-get total-payouts) u1))
    )
    (begin
      (asserts! (is-processor-authorized tx-sender) err-unauthorized)
      (asserts! (get triggered policy-event) err-trigger-not-met)
      (asserts! (is-eq (get status policy) status-triggered) err-policy-inactive)
      (asserts! (<= payout-amount (var-get contract-balance)) err-insufficient-funds)
      
      ;; Execute payout transfer
      (try! (as-contract (stx-transfer? payout-amount tx-sender (get holder policy))))
      
      ;; Record payout
      (map-set payouts
        { payout-id: new-payout-id }
        {
          policy-id: policy-id,
          event-id: event-id,
          amount: payout-amount,
          tier: payout-tier,
          recipient: (get holder policy),
          paid-at: stacks-block-height,
          pm25-level: (get average-pm25 event),
          duration-hours: (get duration-hours event)
        }
      )
      
      ;; Update policy status
      (map-set policies
        { policy-id: policy-id }
        (merge policy { status: status-paid })
      )
      
      (var-set total-payouts new-payout-id)
      (var-set contract-balance (- (var-get contract-balance) payout-amount))
      (ok payout-amount)
    )
  )
)

;; Helper function to calculate payout tier
(define-private (calculate-payout-tier (duration uint) (pm25 uint))
  (if (or (>= duration u24) (>= pm25 u1505))
    tier-extreme
    (if (>= duration u12)
      tier-severe
      (if (>= duration u6)
        tier-moderate
        tier-basic
      )
    )
  )
)

(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    )
    (begin
      (asserts! (is-eq tx-sender (get holder policy)) err-unauthorized)
      (asserts! (is-eq (get status policy) status-active) err-policy-inactive)
      
      (map-set policies
        { policy-id: policy-id }
        (merge policy { status: status-cancelled })
      )
      (ok true)
    )
  )
)

;; Administrative functions

(define-public (add-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-processors
      { processor: processor }
      { authorized: true }
    )
    (ok true)
  )
)

(define-public (remove-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-processors
      { processor: processor }
      { authorized: false }
    )
    (ok true)
  )
)

(define-public (configure-payout-tier
    (tier uint)
    (multiplier uint)
    (min-duration uint)
    (min-pm25 uint)
    (description (string-ascii 50))
  )
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= multiplier u10000) err-invalid-data)
    
    (map-set payout-tiers
      { tier: tier }
      {
        multiplier: multiplier,
        min-duration: min-duration,
        min-pm25: min-pm25,
        description: description
      }
    )
    (ok true)
  )
)

(define-public (fund-contract (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok true)
  )
)

;; Initialize default payout tiers
(map-set payout-tiers { tier: tier-basic } 
  { multiplier: u2500, min-duration: u3, min-pm25: u355, description: "Basic: 3-6h unhealthy" })
(map-set payout-tiers { tier: tier-moderate } 
  { multiplier: u5000, min-duration: u6, min-pm25: u355, description: "Moderate: 6-12h unhealthy" })
(map-set payout-tiers { tier: tier-severe } 
  { multiplier: u7500, min-duration: u12, min-pm25: u555, description: "Severe: 12-24h unhealthy" })
(map-set payout-tiers { tier: tier-extreme } 
  { multiplier: u10000, min-duration: u24, min-pm25: u1505, description: "Extreme: 24h+ or very unhealthy" })

;; Initialize contract owner as authorized processor
(map-set authorized-processors
  { processor: contract-owner }
  { authorized: true }
)