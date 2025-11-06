;; Health Burden Proxy Contract
;; Estimates health impacts from smoke exposure using dose-response curves
;; from historical ER visit data and demographic adjustments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-unauthorized (err u301))
(define-constant err-invalid-data (err u302))
(define-constant err-not-found (err u303))
(define-constant err-calculation-failed (err u304))

;; Age group constants
(define-constant age-group-children u0)      ;; 0-17
(define-constant age-group-adults u1)        ;; 18-64
(define-constant age-group-elderly u2)       ;; 65+

;; Health condition multipliers (scaled by 100)
(define-constant multiplier-asthma u250)     ;; 2.5x
(define-constant multiplier-copd u300)       ;; 3.0x
(define-constant multiplier-heart u220)      ;; 2.2x
(define-constant multiplier-healthy u100)    ;; 1.0x

;; Data Variables
(define-data-var authorized-estimator principal tx-sender)
(define-data-var total-estimates uint u0)
(define-data-var baseline-er-rate uint u50)  ;; Per 100,000 population per day

;; Dose-Response Curves
;; Maps PM2.5 concentration ranges to ER visit multipliers
(define-map dose-response-curves
  { concentration-tier: uint }
  {
    min-pm25: uint,               ;; Minimum PM2.5 (ug/m3 * 10)
    max-pm25: uint,               ;; Maximum PM2.5 (ug/m3 * 10)
    er-multiplier: uint,          ;; Multiplier * 100
    respiratory-multiplier: uint, ;; Specific to respiratory cases
    cardiovascular-multiplier: uint,
    confidence-interval: uint     ;; CI width * 100
  }
)

;; Baseline Health Rates by Location
(define-map baseline-health-rates
  { location-id: uint }
  {
    population: uint,
    baseline-er-visits: uint,     ;; Per day
    respiratory-baseline: uint,
    cardiovascular-baseline: uint,
    last-updated: uint
  }
)

;; Demographic Adjustments
(define-map demographic-profiles
  { location-id: uint, age-group: uint }
  {
    population-share: uint,       ;; Percentage * 100
    vulnerability-factor: uint,   ;; Multiplier * 100
    pre-existing-conditions: uint ;; Percentage * 100
  }
)

;; Health Burden Estimates
(define-map health-burden-estimates
  { location-id: uint, event-id: uint }
  {
    expected-er-visits: uint,
    respiratory-cases: uint,
    cardiovascular-cases: uint,
    total-burden-score: uint,
    calculation-timestamp: uint,
    pm25-exposure: uint
  }
)

;; Historical Event Data for Calibration
(define-map historical-events
  { event-id: uint }
  {
    actual-er-visits: uint,
    predicted-er-visits: uint,
    pm25-average: uint,
    duration-hours: uint,
    location-id: uint
  }
)

;; Authorization
(define-map authorized-estimators
  { estimator: principal }
  { authorized: bool }
)

;; Read-only functions

(define-read-only (get-dose-response (concentration-tier uint))
  (map-get? dose-response-curves { concentration-tier: concentration-tier })
)

(define-read-only (get-baseline-rate (location-id uint))
  (map-get? baseline-health-rates { location-id: location-id })
)

(define-read-only (get-demographic-profile (location-id uint) (age-group uint))
  (map-get? demographic-profiles { location-id: location-id, age-group: age-group })
)

(define-read-only (get-health-burden (location-id uint) (event-id uint))
  (map-get? health-burden-estimates { location-id: location-id, event-id: event-id })
)

(define-read-only (get-historical-event (event-id uint))
  (map-get? historical-events { event-id: event-id })
)

(define-read-only (is-estimator-authorized (estimator principal))
  (default-to 
    false
    (get authorized (map-get? authorized-estimators { estimator: estimator }))
  )
)

(define-read-only (get-estimate-count)
  (var-get total-estimates)
)

(define-read-only (calculate-tier-from-pm25 (pm25 uint))
  (if (< pm25 u355)
    u0
    (if (< pm25 u555)
      u1
      (if (< pm25 u1505)
        u2
        (if (< pm25 u2505)
          u3
          u4
        )
      )
    )
  )
)

;; Public functions

(define-public (set-dose-response-curve
    (concentration-tier uint)
    (min-pm25 uint)
    (max-pm25 uint)
    (er-multiplier uint)
    (respiratory-multiplier uint)
    (cardiovascular-multiplier uint)
    (confidence-interval uint)
  )
  (begin
    (asserts! (is-estimator-authorized tx-sender) err-unauthorized)
    (asserts! (< min-pm25 max-pm25) err-invalid-data)
    (asserts! (> er-multiplier u0) err-invalid-data)
    
    (map-set dose-response-curves
      { concentration-tier: concentration-tier }
      {
        min-pm25: min-pm25,
        max-pm25: max-pm25,
        er-multiplier: er-multiplier,
        respiratory-multiplier: respiratory-multiplier,
        cardiovascular-multiplier: cardiovascular-multiplier,
        confidence-interval: confidence-interval
      }
    )
    (ok true)
  )
)

(define-public (update-baseline-rates
    (location-id uint)
    (population uint)
    (baseline-er-visits uint)
    (respiratory-baseline uint)
    (cardiovascular-baseline uint)
  )
  (begin
    (asserts! (is-estimator-authorized tx-sender) err-unauthorized)
    (asserts! (> population u0) err-invalid-data)
    
    (map-set baseline-health-rates
      { location-id: location-id }
      {
        population: population,
        baseline-er-visits: baseline-er-visits,
        respiratory-baseline: respiratory-baseline,
        cardiovascular-baseline: cardiovascular-baseline,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (set-demographic-profile
    (location-id uint)
    (age-group uint)
    (population-share uint)
    (vulnerability-factor uint)
    (pre-existing-conditions uint)
  )
  (begin
    (asserts! (is-estimator-authorized tx-sender) err-unauthorized)
    (asserts! (<= population-share u10000) err-invalid-data)
    (asserts! (<= age-group u2) err-invalid-data)
    
    (map-set demographic-profiles
      { location-id: location-id, age-group: age-group }
      {
        population-share: population-share,
        vulnerability-factor: vulnerability-factor,
        pre-existing-conditions: pre-existing-conditions
      }
    )
    (ok true)
  )
)

(define-public (estimate-health-burden
    (location-id uint)
    (event-id uint)
    (pm25-exposure uint)
    (duration-hours uint)
  )
  (let
    (
      (tier (calculate-tier-from-pm25 pm25-exposure))
      (dose-response (unwrap! (map-get? dose-response-curves { concentration-tier: tier }) err-not-found))
      (baseline (unwrap! (map-get? baseline-health-rates { location-id: location-id }) err-not-found))
      (er-multiplier (get er-multiplier dose-response))
      (expected-er (* (get baseline-er-visits baseline) er-multiplier))
      (respiratory-cases (* (get respiratory-baseline baseline) (get respiratory-multiplier dose-response)))
      (cardiovascular-cases (* (get cardiovascular-baseline baseline) (get cardiovascular-multiplier dose-response)))
      (total-burden (+ expected-er respiratory-cases))
    )
    (begin
      (asserts! (is-estimator-authorized tx-sender) err-unauthorized)
      
      (map-set health-burden-estimates
        { location-id: location-id, event-id: event-id }
        {
          expected-er-visits: (/ expected-er u100),
          respiratory-cases: (/ respiratory-cases u100),
          cardiovascular-cases: (/ cardiovascular-cases u100),
          total-burden-score: (/ total-burden u100),
          calculation-timestamp: stacks-block-height,
          pm25-exposure: pm25-exposure
        }
      )
      
      (var-set total-estimates (+ (var-get total-estimates) u1))
      (ok (/ total-burden u100))
    )
  )
)

(define-public (apply-demographic-adjustment
    (location-id uint)
    (base-estimate uint)
    (age-groups (list 3 uint))
  )
  (let
    (
      (adjusted-estimate (fold adjust-for-age-group age-groups base-estimate))
    )
    (begin
      (asserts! (is-estimator-authorized tx-sender) err-unauthorized)
      (ok adjusted-estimate)
    )
  )
)

;; Helper function for demographic adjustment
(define-private (adjust-for-age-group (age-group uint) (current-estimate uint))
  (let
    (
      (profile (map-get? demographic-profiles { location-id: u0, age-group: age-group }))
    )
    (match profile
      demo-data
        (let
          (
            (share (get population-share demo-data))
            (vulnerability (get vulnerability-factor demo-data))
            (adjustment (* (* current-estimate share) vulnerability))
          )
          (+ current-estimate (/ adjustment u1000000))
        )
      current-estimate
    )
  )
)

(define-public (record-historical-event
    (event-id uint)
    (actual-er-visits uint)
    (predicted-er-visits uint)
    (pm25-average uint)
    (duration-hours uint)
    (location-id uint)
  )
  (begin
    (asserts! (is-estimator-authorized tx-sender) err-unauthorized)
    
    (map-set historical-events
      { event-id: event-id }
      {
        actual-er-visits: actual-er-visits,
        predicted-er-visits: predicted-er-visits,
        pm25-average: pm25-average,
        duration-hours: duration-hours,
        location-id: location-id
      }
    )
    (ok true)
  )
)

;; Administrative functions

(define-public (add-estimator (estimator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-estimators
      { estimator: estimator }
      { authorized: true }
    )
    (ok true)
  )
)

(define-public (remove-estimator (estimator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-estimators
      { estimator: estimator }
      { authorized: false }
    )
    (ok true)
  )
)

(define-public (update-baseline-er-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (var-set baseline-er-rate new-rate)
    (ok true)
  )
)

;; Initialize contract owner as authorized estimator
(map-set authorized-estimators
  { estimator: contract-owner }
  { authorized: true }
)