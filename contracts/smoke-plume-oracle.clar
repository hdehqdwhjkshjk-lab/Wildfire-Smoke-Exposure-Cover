;; Smoke Plume Oracle Contract
;; Manages authoritative data feeds for wildfire smoke events including satellite FRP,
;; plume height measurements, and HRRR-Smoke modeled PM2.5 concentrations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-invalid-data (err u102))
(define-constant err-data-not-found (err u103))
(define-constant err-stale-data (err u104))
(define-constant max-data-age u86400) ;; 24 hours in seconds

;; Data Variables
(define-data-var oracle-operator principal tx-sender)
(define-data-var min-confidence uint u70) ;; Minimum 70% confidence
(define-data-var data-submission-count uint u0)

;; Fire Data Structure
(define-map fire-readings
  { fire-id: uint }
  {
    frp: uint,                    ;; Fire Radiative Power in MW
    plume-height: uint,           ;; Plume height in meters
    latitude: int,                ;; Latitude * 1000000
    longitude: int,               ;; Longitude * 1000000
    timestamp: uint,              ;; Block height
    confidence: uint,             ;; Confidence level 0-100
    satellite-source: (string-ascii 20),
    submitted-by: principal
  }
)

;; PM2.5 Concentration Data
(define-map smoke-concentrations
  { location-id: uint, timestamp: uint }
  {
    pm25-concentration: uint,     ;; PM2.5 in ug/m3 * 10
    wildfire-attribution: uint,   ;; Percentage from wildfire 0-100
    model-source: (string-ascii 20),
    grid-lat: int,
    grid-lon: int,
    quality-flag: uint,           ;; 0=good, 1=moderate, 2=poor
    submitted-by: principal
  }
)

;; Active Fire Tracking
(define-map active-fires
  { fire-id: uint }
  { is-active: bool, last-update: uint }
)

;; Location Registry for efficient querying
(define-map location-registry
  { location-id: uint }
  { grid-lat: int, grid-lon: int, name: (string-ascii 30) }
)

;; Authorization map for oracle operators
(define-map authorized-operators
  { operator: principal }
  { authorized: bool, added-at: uint }
)

;; Read-only functions

(define-read-only (get-fire-intensity (fire-id uint))
  (map-get? fire-readings { fire-id: fire-id })
)

(define-read-only (get-smoke-concentration (location-id uint) (timestamp uint))
  (map-get? smoke-concentrations { location-id: location-id, timestamp: timestamp })
)

(define-read-only (is-fire-active (fire-id uint))
  (default-to 
    { is-active: false, last-update: u0 }
    (map-get? active-fires { fire-id: fire-id })
  )
)

(define-read-only (get-location-info (location-id uint))
  (map-get? location-registry { location-id: location-id })
)

(define-read-only (is-operator-authorized (operator principal))
  (default-to 
    false
    (get authorized (map-get? authorized-operators { operator: operator }))
  )
)

(define-read-only (get-min-confidence)
  (var-get min-confidence)
)

(define-read-only (get-submission-count)
  (var-get data-submission-count)
)

(define-read-only (is-data-fresh (timestamp uint))
  (let ((current-time stacks-block-height))
    (< (- current-time timestamp) max-data-age)
  )
)

;; Public functions

(define-public (submit-fire-data 
    (fire-id uint)
    (frp uint)
    (plume-height uint)
    (latitude int)
    (longitude int)
    (confidence uint)
    (satellite-source (string-ascii 20))
  )
  (begin
    (asserts! (is-operator-authorized tx-sender) err-unauthorized)
    (asserts! (>= confidence (var-get min-confidence)) err-invalid-data)
    (asserts! (> frp u0) err-invalid-data)
    
    (map-set fire-readings
      { fire-id: fire-id }
      {
        frp: frp,
        plume-height: plume-height,
        latitude: latitude,
        longitude: longitude,
        timestamp: stacks-block-height,
        confidence: confidence,
        satellite-source: satellite-source,
        submitted-by: tx-sender
      }
    )
    
    (map-set active-fires
      { fire-id: fire-id }
      { is-active: true, last-update: stacks-block-height }
    )
    
    (var-set data-submission-count (+ (var-get data-submission-count) u1))
    (ok fire-id)
  )
)

(define-public (submit-model-concentration
    (location-id uint)
    (pm25-concentration uint)
    (wildfire-attribution uint)
    (model-source (string-ascii 20))
    (grid-lat int)
    (grid-lon int)
    (quality-flag uint)
  )
  (begin
    (asserts! (is-operator-authorized tx-sender) err-unauthorized)
    (asserts! (<= wildfire-attribution u100) err-invalid-data)
    (asserts! (<= quality-flag u2) err-invalid-data)
    
    (map-set smoke-concentrations
      { location-id: location-id, timestamp: stacks-block-height }
      {
        pm25-concentration: pm25-concentration,
        wildfire-attribution: wildfire-attribution,
        model-source: model-source,
        grid-lat: grid-lat,
        grid-lon: grid-lon,
        quality-flag: quality-flag,
        submitted-by: tx-sender
      }
    )
    
    (var-set data-submission-count (+ (var-get data-submission-count) u1))
    (ok true)
  )
)

(define-public (deactivate-fire (fire-id uint))
  (begin
    (asserts! (is-operator-authorized tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? fire-readings { fire-id: fire-id })) err-data-not-found)
    
    (map-set active-fires
      { fire-id: fire-id }
      { is-active: false, last-update: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (register-location
    (location-id uint)
    (grid-lat int)
    (grid-lon int)
    (name (string-ascii 30))
  )
  (begin
    (asserts! (is-operator-authorized tx-sender) err-unauthorized)
    
    (map-set location-registry
      { location-id: location-id }
      { grid-lat: grid-lat, grid-lon: grid-lon, name: name }
    )
    (ok true)
  )
)

;; Administrative functions

(define-public (add-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-operators
      { operator: operator }
      { authorized: true, added-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (remove-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-operators
      { operator: operator }
      { authorized: false, added-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (update-min-confidence (new-confidence uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-confidence u100) err-invalid-data)
    
    (var-set min-confidence new-confidence)
    (ok true)
  )
)

(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set oracle-operator new-owner)
    (ok true)
  )
)

;; Initialize contract owner as authorized operator
(map-set authorized-operators
  { operator: contract-owner }
  { authorized: true, added-at: u0 }
)