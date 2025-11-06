;; Downwind Exposure Index Contract
;; Calculates population-weighted smoke exposure using trajectory analysis
;; from HYSPLIT/FLEXPART models and residence time weighting over census grids

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-unauthorized (err u201))
(define-constant err-invalid-data (err u202))
(define-constant err-location-not-found (err u203))
(define-constant err-calculation-error (err u204))

;; Exposure severity levels
(define-constant severity-good u0)
(define-constant severity-moderate u1)
(define-constant severity-unhealthy-sensitive u2)
(define-constant severity-unhealthy u3)
(define-constant severity-very-unhealthy u4)
(define-constant severity-hazardous u5)

;; Thresholds for PM2.5 (in ug/m3 * 10)
(define-constant threshold-moderate u125)       ;; 12.5
(define-constant threshold-unhealthy-sens u355) ;; 35.5
(define-constant threshold-unhealthy u555)      ;; 55.5
(define-constant threshold-very-unhealthy u1505);; 150.5
(define-constant threshold-hazardous u2505)     ;; 250.5

;; Data Variables
(define-data-var authorized-calculator principal tx-sender)
(define-data-var total-calculations uint u0)
(define-data-var population-scale-factor uint u100) ;; For weighting calculations

;; Population Grid Data
(define-map population-grids
  { grid-id: uint }
  {
    population: uint,
    grid-lat: int,
    grid-lon: int,
    area-km2: uint,
    last-updated: uint
  }
)

;; Trajectory Weight Data
(define-map trajectory-weights
  { trajectory-id: uint, grid-id: uint }
  {
    residence-time: uint,         ;; Hours * 100
    plume-overlap: uint,          ;; Percentage 0-100
    wind-direction: uint,         ;; Degrees 0-360
    atmospheric-stability: uint,  ;; 1-6 (Pasquill scale)
    calculated-at: uint
  }
)

;; Exposure Index Results
(define-map exposure-indices
  { location-id: uint, event-id: uint }
  {
    raw-exposure: uint,
    population-weighted: uint,
    severity-level: uint,
    calculation-timestamp: uint,
    trajectory-id: uint,
    grid-count: uint
  }
)

;; Terrain and Meteorological Factors
(define-map terrain-factors
  { grid-id: uint }
  {
    elevation: uint,              ;; Meters
    terrain-roughness: uint,      ;; 0-100 scale
    mixing-height: uint,          ;; Meters
    last-updated: uint
  }
)

;; Authorization for calculators
(define-map authorized-calculators
  { calculator: principal }
  { authorized: bool }
)

;; Read-only functions

(define-read-only (get-exposure-index (location-id uint) (event-id uint))
  (map-get? exposure-indices { location-id: location-id, event-id: event-id })
)

(define-read-only (get-population-grid (grid-id uint))
  (map-get? population-grids { grid-id: grid-id })
)

(define-read-only (get-trajectory-weight (trajectory-id uint) (grid-id uint))
  (map-get? trajectory-weights { trajectory-id: trajectory-id, grid-id: grid-id })
)

(define-read-only (get-terrain-factors (grid-id uint))
  (map-get? terrain-factors { grid-id: grid-id })
)

(define-read-only (is-calculator-authorized (calculator principal))
  (default-to 
    false
    (get authorized (map-get? authorized-calculators { calculator: calculator }))
  )
)

(define-read-only (get-calculation-count)
  (var-get total-calculations)
)

(define-read-only (classify-severity (pm25-concentration uint))
  (if (< pm25-concentration threshold-moderate)
    severity-good
    (if (< pm25-concentration threshold-unhealthy-sens)
      severity-moderate
      (if (< pm25-concentration threshold-unhealthy)
        severity-unhealthy-sensitive
        (if (< pm25-concentration threshold-very-unhealthy)
          severity-unhealthy
          (if (< pm25-concentration threshold-hazardous)
            severity-very-unhealthy
            severity-hazardous
          )
        )
      )
    )
  )
)

;; Public functions

(define-public (update-population-grid
    (grid-id uint)
    (population uint)
    (grid-lat int)
    (grid-lon int)
    (area-km2 uint)
  )
  (begin
    (asserts! (is-calculator-authorized tx-sender) err-unauthorized)
    (asserts! (> population u0) err-invalid-data)
    (asserts! (> area-km2 u0) err-invalid-data)
    
    (map-set population-grids
      { grid-id: grid-id }
      {
        population: population,
        grid-lat: grid-lat,
        grid-lon: grid-lon,
        area-km2: area-km2,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (calculate-trajectory-weight
    (trajectory-id uint)
    (grid-id uint)
    (residence-time uint)
    (plume-overlap uint)
    (wind-direction uint)
    (atmospheric-stability uint)
  )
  (begin
    (asserts! (is-calculator-authorized tx-sender) err-unauthorized)
    (asserts! (<= plume-overlap u100) err-invalid-data)
    (asserts! (< wind-direction u360) err-invalid-data)
    (asserts! (and (>= atmospheric-stability u1) (<= atmospheric-stability u6)) err-invalid-data)
    
    (map-set trajectory-weights
      { trajectory-id: trajectory-id, grid-id: grid-id }
      {
        residence-time: residence-time,
        plume-overlap: plume-overlap,
        wind-direction: wind-direction,
        atmospheric-stability: atmospheric-stability,
        calculated-at: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (calculate-exposure-index
    (location-id uint)
    (event-id uint)
    (trajectory-id uint)
    (grid-ids (list 10 uint))
    (pm25-concentration uint)
  )
  (let
    (
      (total-weighted-exposure (fold accumulate-grid-exposure grid-ids u0))
      (severity (classify-severity pm25-concentration))
      (grid-count (len grid-ids))
    )
    (begin
      (asserts! (is-calculator-authorized tx-sender) err-unauthorized)
      (asserts! (> grid-count u0) err-invalid-data)
      
      (map-set exposure-indices
        { location-id: location-id, event-id: event-id }
        {
          raw-exposure: pm25-concentration,
          population-weighted: total-weighted-exposure,
          severity-level: severity,
          calculation-timestamp: stacks-block-height,
          trajectory-id: trajectory-id,
          grid-count: grid-count
        }
      )
      
      (var-set total-calculations (+ (var-get total-calculations) u1))
      (ok total-weighted-exposure)
    )
  )
)

;; Helper function for fold operation
(define-private (accumulate-grid-exposure (grid-id uint) (accumulated uint))
  (let
    (
      (pop-data (map-get? population-grids { grid-id: grid-id }))
      (weight (default-to u1 (get residence-time (map-get? trajectory-weights { trajectory-id: u0, grid-id: grid-id }))))
    )
    (match pop-data
      grid-info
        (+ accumulated (* (get population grid-info) weight))
      accumulated
    )
  )
)

(define-public (update-terrain-factors
    (grid-id uint)
    (elevation uint)
    (terrain-roughness uint)
    (mixing-height uint)
  )
  (begin
    (asserts! (is-calculator-authorized tx-sender) err-unauthorized)
    (asserts! (<= terrain-roughness u100) err-invalid-data)
    
    (map-set terrain-factors
      { grid-id: grid-id }
      {
        elevation: elevation,
        terrain-roughness: terrain-roughness,
        mixing-height: mixing-height,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (batch-update-grids
    (grid-ids (list 5 uint))
    (populations (list 5 uint))
  )
  (begin
    (asserts! (is-calculator-authorized tx-sender) err-unauthorized)
    (asserts! (is-eq (len grid-ids) (len populations)) err-invalid-data)
    (ok true)
  )
)

;; Administrative functions

(define-public (add-calculator (calculator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-calculators
      { calculator: calculator }
      { authorized: true }
    )
    (ok true)
  )
)

(define-public (remove-calculator (calculator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-calculators
      { calculator: calculator }
      { authorized: false }
    )
    (ok true)
  )
)

(define-public (update-scale-factor (new-factor uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-factor u0) err-invalid-data)
    
    (var-set population-scale-factor new-factor)
    (ok true)
  )
)

;; Initialize contract owner as authorized calculator
(map-set authorized-calculators
  { calculator: contract-owner }
  { authorized: true }
)