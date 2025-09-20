;; Volunteer Recognition Smart Contract
;; Record volunteer contributions and recognize community service hours

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u600))
(define-constant ERR-VOLUNTEER-NOT-FOUND (err u601))
(define-constant ERR-INVALID-DATA (err u602))
(define-constant ERR-ALREADY-EXISTS (err u603))
(define-constant ERR-HOURS-NOT-FOUND (err u604))

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var volunteer-id-counter uint u0)
(define-data-var log-id-counter uint u0)
(define-data-var badge-id-counter uint u0)
(define-data-var certification-id-counter uint u0)

;; Achievement levels
(define-constant BRONZE-HOURS u10)
(define-constant SILVER-HOURS u50)
(define-constant GOLD-HOURS u100)
(define-constant PLATINUM-HOURS u250)

;; Data maps
(define-map volunteers
  { volunteer-id: uint }
  {
    volunteer-address: principal,
    name: (string-ascii 100),
    email: (string-ascii 100),
    skills: (string-ascii 200),
    total-hours: uint,
    programs-participated: uint,
    achievement-level: (string-ascii 20),
    joined-at: uint,
    verified: bool
  }
)

(define-map volunteer-hours
  { log-id: uint }
  {
    volunteer-id: uint,
    program-id: uint,
    activity: (string-ascii 100),
    hours: uint,
    date: uint,
    verified-by: (optional principal),
    verified-at: (optional uint),
    description: (string-ascii 300),
    impact-score: uint
  }
)

(define-map achievement-badges
  { badge-id: uint }
  {
    volunteer-id: uint,
    badge-name: (string-ascii 50),
    badge-type: (string-ascii 30),
    earned-date: uint,
    criteria: (string-ascii 200),
    hours-required: uint
  }
)

(define-map skill-certifications
  { certification-id: uint }
  {
    volunteer-id: uint,
    skill-name: (string-ascii 100),
    certification-body: (string-ascii 100),
    issue-date: uint,
    expiry-date: uint,
    verified: bool
  }
)

(define-map program-volunteer-stats
  { program-id: uint }
  {
    total-volunteers: uint,
    total-hours: uint,
    average-hours-per-volunteer: uint,
    most-active-volunteer: uint,
    last-updated: uint
  }
)

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-volunteer-owner (volunteer-id uint))
  (match (map-get? volunteers { volunteer-id: volunteer-id })
    volunteer (is-eq tx-sender (get volunteer-address volunteer))
    false
  )
)

(define-private (calculate-achievement-level (total-hours uint))
  (if (>= total-hours PLATINUM-HOURS)
    "platinum"
    (if (>= total-hours GOLD-HOURS)
      "gold"
      (if (>= total-hours SILVER-HOURS)
        "silver"
        (if (>= total-hours BRONZE-HOURS)
          "bronze"
          "newcomer"
        )
      )
    )
  )
)

(define-private (award-achievement-badge (volunteer-id uint) (total-hours uint))
  (let (
    (new-badge-id (+ (var-get badge-id-counter) u1))
    (achievement-level (calculate-achievement-level total-hours))
  )
    (if (or
          (is-eq total-hours BRONZE-HOURS)
          (is-eq total-hours SILVER-HOURS)
          (is-eq total-hours GOLD-HOURS)
          (is-eq total-hours PLATINUM-HOURS)
        )
      (begin
        (map-set achievement-badges
          { badge-id: new-badge-id }
          {
            volunteer-id: volunteer-id,
            badge-name: achievement-level,
            badge-type: "hours",
            earned-date: burn-block-height,
            criteria: "Total volunteer hours milestone",
            hours-required: total-hours
          }
        )
        (var-set badge-id-counter new-badge-id)
        true
      )
      false
    )
  )
)

;; Public functions

;; Register new volunteer
(define-public (register-volunteer
    (name (string-ascii 100))
    (email (string-ascii 100))
    (skills (string-ascii 200))
  )
  (let (
    (new-volunteer-id (+ (var-get volunteer-id-counter) u1))
  )
    (asserts! (> (len name) u0) ERR-INVALID-DATA)
    (asserts! (> (len email) u0) ERR-INVALID-DATA)
    
    (map-set volunteers
      { volunteer-id: new-volunteer-id }
      {
        volunteer-address: tx-sender,
        name: name,
        email: email,
        skills: skills,
        total-hours: u0,
        programs-participated: u0,
        achievement-level: "newcomer",
        joined-at: burn-block-height,
        verified: false
      }
    )
    
    (var-set volunteer-id-counter new-volunteer-id)
    (ok new-volunteer-id)
  )
)

;; Log volunteer hours
(define-public (log-volunteer-hours
    (volunteer-id uint)
    (program-id uint)
    (activity (string-ascii 100))
    (hours uint)
    (date uint)
    (description (string-ascii 300))
  )
  (let (
    (new-log-id (+ (var-get log-id-counter) u1))
  )
    (asserts! (is-volunteer-owner volunteer-id) ERR-NOT-AUTHORIZED)
    (asserts! (> hours u0) ERR-INVALID-DATA)
    (asserts! (> (len activity) u0) ERR-INVALID-DATA)
    
    (map-set volunteer-hours
      { log-id: new-log-id }
      {
        volunteer-id: volunteer-id,
        program-id: program-id,
        activity: activity,
        hours: hours,
        date: date,
        verified-by: none,
        verified-at: none,
        description: description,
        impact-score: u0
      }
    )
    
    (var-set log-id-counter new-log-id)
    (ok new-log-id)
  )
)

;; Verify volunteer hours
(define-public (verify-volunteer-hours (log-id uint) (impact-score uint))
  (match (map-get? volunteer-hours { log-id: log-id })
    hours-log
    (begin
      (asserts! (<= impact-score u100) ERR-INVALID-DATA)
      
      (map-set volunteer-hours
        { log-id: log-id }
        (merge hours-log {
          verified-by: (some tx-sender),
          verified-at: (some burn-block-height),
          impact-score: impact-score
        })
      )
      
      ;; Update volunteer total hours
      (match (map-get? volunteers { volunteer-id: (get volunteer-id hours-log) })
        volunteer
        (let (
          (new-total-hours (+ (get total-hours volunteer) (get hours hours-log)))
          (new-achievement-level (calculate-achievement-level new-total-hours))
        )
          (map-set volunteers
            { volunteer-id: (get volunteer-id hours-log) }
            (merge volunteer {
              total-hours: new-total-hours,
              achievement-level: new-achievement-level
            })
          )
          
          ;; Award achievement badge if milestone reached
          (award-achievement-badge (get volunteer-id hours-log) new-total-hours)
        )
        false
      )
      
      (ok true)
    )
    ERR-HOURS-NOT-FOUND
  )
)

;; Add skill certification
(define-public (add-skill-certification
    (volunteer-id uint)
    (skill-name (string-ascii 100))
    (certification-body (string-ascii 100))
    (expiry-date uint)
  )
  (let (
    (new-cert-id (+ (var-get certification-id-counter) u1))
  )
    (asserts! (is-volunteer-owner volunteer-id) ERR-NOT-AUTHORIZED)
    (asserts! (> (len skill-name) u0) ERR-INVALID-DATA)
    (asserts! (> expiry-date burn-block-height) ERR-INVALID-DATA)
    
    (map-set skill-certifications
      { certification-id: new-cert-id }
      {
        volunteer-id: volunteer-id,
        skill-name: skill-name,
        certification-body: certification-body,
        issue-date: burn-block-height,
        expiry-date: expiry-date,
        verified: false
      }
    )
    
    (var-set certification-id-counter new-cert-id)
    (ok new-cert-id)
  )
)

;; Verify volunteer
(define-public (verify-volunteer (volunteer-id uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    
    (match (map-get? volunteers { volunteer-id: volunteer-id })
      volunteer
      (begin
        (map-set volunteers
          { volunteer-id: volunteer-id }
          (merge volunteer { verified: true })
        )
        (ok true)
      )
      ERR-VOLUNTEER-NOT-FOUND
    )
  )
)

;; Update volunteer profile
(define-public (update-volunteer-profile (volunteer-id uint) (skills (string-ascii 200)))
  (begin
    (asserts! (is-volunteer-owner volunteer-id) ERR-NOT-AUTHORIZED)
    
    (match (map-get? volunteers { volunteer-id: volunteer-id })
      volunteer
      (begin
        (map-set volunteers
          { volunteer-id: volunteer-id }
          (merge volunteer { skills: skills })
        )
        (ok true)
      )
      ERR-VOLUNTEER-NOT-FOUND
    )
  )
)

;; Read-only functions

;; Get volunteer details
(define-read-only (get-volunteer (volunteer-id uint))
  (map-get? volunteers { volunteer-id: volunteer-id })
)

;; Get volunteer hours log
(define-read-only (get-volunteer-hours (log-id uint))
  (map-get? volunteer-hours { log-id: log-id })
)

;; Get achievement badge
(define-read-only (get-achievement-badge (badge-id uint))
  (map-get? achievement-badges { badge-id: badge-id })
)

;; Get skill certification
(define-read-only (get-skill-certification (certification-id uint))
  (map-get? skill-certifications { certification-id: certification-id })
)

;; Get program volunteer stats
(define-read-only (get-program-volunteer-stats (program-id uint))
  (map-get? program-volunteer-stats { program-id: program-id })
)

;; Get counters
(define-read-only (get-counters)
  {
    volunteers: (var-get volunteer-id-counter),
    hours-logs: (var-get log-id-counter),
    badges: (var-get badge-id-counter),
    certifications: (var-get certification-id-counter)
  }
)
