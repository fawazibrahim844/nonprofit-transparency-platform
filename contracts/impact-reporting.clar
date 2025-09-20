;; Impact Reporting Smart Contract
;; Verify and report measurable outcomes from funded programs

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u500))
(define-constant ERR-REPORT-NOT-FOUND (err u501))
(define-constant ERR-INVALID-DATA (err u502))
(define-constant ERR-ALREADY-EXISTS (err u503))
(define-constant ERR-PROGRAM-NOT-FOUND (err u504))

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var report-id-counter uint u0)
(define-data-var milestone-id-counter uint u0)
(define-data-var verification-id-counter uint u0)

;; Data maps
(define-map impact-reports
  { report-id: uint }
  {
    program-id: uint,
    reporter: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    metrics: (string-ascii 300),
    beneficiaries-served: uint,
    funds-utilized: uint,
    outcomes: (string-ascii 400),
    evidence-hash: (string-ascii 64),
    verification-status: (string-ascii 20),
    created-at: uint,
    verified-at: (optional uint)
  }
)

(define-map program-milestones
  { milestone-id: uint }
  {
    program-id: uint,
    milestone-name: (string-ascii 100),
    target-date: uint,
    completion-date: (optional uint),
    completion-percentage: uint,
    description: (string-ascii 300),
    status: (string-ascii 20),
    created-by: principal
  }
)

(define-map community-verifications
  { verification-id: uint }
  {
    report-id: uint,
    verifier: principal,
    verification-score: uint,
    comments: (string-ascii 300),
    verified-at: uint,
    credible: bool
  }
)

(define-map program-outcomes
  { program-id: uint }
  {
    total-reports: uint,
    verified-reports: uint,
    total-beneficiaries: uint,
    funds-allocated: uint,
    funds-utilized: uint,
    success-rate: uint,
    last-updated: uint
  }
)

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (calculate-success-rate (verified uint) (total uint))
  (if (> total u0)
    (/ (* verified u100) total)
    u0
  )
)

;; Public functions

;; Submit impact report
(define-public (submit-impact-report
    (program-id uint)
    (title (string-ascii 100))
    (description (string-ascii 500))
    (metrics (string-ascii 300))
    (beneficiaries-served uint)
    (funds-utilized uint)
    (outcomes (string-ascii 400))
    (evidence-hash (string-ascii 64))
  )
  (let (
    (new-report-id (+ (var-get report-id-counter) u1))
  )
    (asserts! (> program-id u0) ERR-INVALID-DATA)
    (asserts! (> (len title) u0) ERR-INVALID-DATA)
    (asserts! (> (len description) u0) ERR-INVALID-DATA)
    (asserts! (> beneficiaries-served u0) ERR-INVALID-DATA)
    
    (map-set impact-reports
      { report-id: new-report-id }
      {
        program-id: program-id,
        reporter: tx-sender,
        title: title,
        description: description,
        metrics: metrics,
        beneficiaries-served: beneficiaries-served,
        funds-utilized: funds-utilized,
        outcomes: outcomes,
        evidence-hash: evidence-hash,
        verification-status: "pending",
        created-at: burn-block-height,
        verified-at: none
      }
    )
    
    ;; Update program outcomes
    (match (map-get? program-outcomes { program-id: program-id })
      outcome
      (map-set program-outcomes
        { program-id: program-id }
        (merge outcome {
          total-reports: (+ (get total-reports outcome) u1),
          total-beneficiaries: (+ (get total-beneficiaries outcome) beneficiaries-served),
          funds-utilized: (+ (get funds-utilized outcome) funds-utilized),
          last-updated: burn-block-height
        })
      )
      (map-set program-outcomes
        { program-id: program-id }
        {
          total-reports: u1,
          verified-reports: u0,
          total-beneficiaries: beneficiaries-served,
          funds-allocated: u0,
          funds-utilized: funds-utilized,
          success-rate: u0,
          last-updated: burn-block-height
        }
      )
    )
    
    (var-set report-id-counter new-report-id)
    (ok new-report-id)
  )
)

;; Verify impact report
(define-public (verify-impact-report (report-id uint) (verification-score uint) (comments (string-ascii 300)))
  (let (
    (new-verification-id (+ (var-get verification-id-counter) u1))
    (credible (>= verification-score u70))
  )
    (asserts! (<= verification-score u100) ERR-INVALID-DATA)
    
    (match (map-get? impact-reports { report-id: report-id })
      report
      (begin
        (map-set community-verifications
          { verification-id: new-verification-id }
          {
            report-id: report-id,
            verifier: tx-sender,
            verification-score: verification-score,
            comments: comments,
            verified-at: burn-block-height,
            credible: credible
          }
        )
        
        ;; Update report verification status if credible
        (if credible
          (begin
            (map-set impact-reports
              { report-id: report-id }
              (merge report {
                verification-status: "verified",
                verified-at: (some burn-block-height)
              })
            )
            ;; Update program verified reports count
            (match (map-get? program-outcomes { program-id: (get program-id report) })
              outcome
              (let (
                (new-verified (+ (get verified-reports outcome) u1))
                (total (get total-reports outcome))
              )
                (map-set program-outcomes
                  { program-id: (get program-id report) }
                  (merge outcome {
                    verified-reports: new-verified,
                    success-rate: (calculate-success-rate new-verified total)
                  })
                )
              )
              false
            )
          )
          true
        )
        
        (var-set verification-id-counter new-verification-id)
        (ok new-verification-id)
      )
      ERR-REPORT-NOT-FOUND
    )
  )
)

;; Create program milestone
(define-public (create-milestone
    (program-id uint)
    (milestone-name (string-ascii 100))
    (target-date uint)
    (description (string-ascii 300))
  )
  (let (
    (new-milestone-id (+ (var-get milestone-id-counter) u1))
  )
    (asserts! (> program-id u0) ERR-INVALID-DATA)
    (asserts! (> (len milestone-name) u0) ERR-INVALID-DATA)
    (asserts! (> target-date burn-block-height) ERR-INVALID-DATA)
    
    (map-set program-milestones
      { milestone-id: new-milestone-id }
      {
        program-id: program-id,
        milestone-name: milestone-name,
        target-date: target-date,
        completion-date: none,
        completion-percentage: u0,
        description: description,
        status: "pending",
        created-by: tx-sender
      }
    )
    
    (var-set milestone-id-counter new-milestone-id)
    (ok new-milestone-id)
  )
)

;; Update milestone progress
(define-public (update-milestone-progress (milestone-id uint) (completion-percentage uint))
  (match (map-get? program-milestones { milestone-id: milestone-id })
    milestone
    (begin
      (asserts! (is-eq tx-sender (get created-by milestone)) ERR-NOT-AUTHORIZED)
      (asserts! (<= completion-percentage u100) ERR-INVALID-DATA)
      
      (map-set program-milestones
        { milestone-id: milestone-id }
        (merge milestone {
          completion-percentage: completion-percentage,
          completion-date: (if (is-eq completion-percentage u100)
                             (some burn-block-height)
                             none),
          status: (if (is-eq completion-percentage u100)
                    "completed"
                    "in-progress")
        })
      )
      (ok true)
    )
    ERR-REPORT-NOT-FOUND
  )
)

;; Read-only functions

;; Get impact report
(define-read-only (get-impact-report (report-id uint))
  (map-get? impact-reports { report-id: report-id })
)

;; Get milestone
(define-read-only (get-milestone (milestone-id uint))
  (map-get? program-milestones { milestone-id: milestone-id })
)

;; Get verification
(define-read-only (get-verification (verification-id uint))
  (map-get? community-verifications { verification-id: verification-id })
)

;; Get program outcomes
(define-read-only (get-program-outcomes (program-id uint))
  (map-get? program-outcomes { program-id: program-id })
)

;; Get counters
(define-read-only (get-counters)
  {
    reports: (var-get report-id-counter),
    milestones: (var-get milestone-id-counter),
    verifications: (var-get verification-id-counter)
  }
)
