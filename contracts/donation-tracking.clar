;; Donation Tracking Smart Contract
;; Track all donations and their allocation to specific programs

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-DONATION-NOT-FOUND (err u401))
(define-constant ERR-PROGRAM-NOT-FOUND (err u402))
(define-constant ERR-INVALID-AMOUNT (err u403))
(define-constant ERR-ALREADY-EXISTS (err u404))
(define-constant ERR-INSUFFICIENT-FUNDS (err u405))
(define-constant ERR-INVALID-DATA (err u406))

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var donation-id-counter uint u0)
(define-data-var program-id-counter uint u0)
(define-data-var allocation-id-counter uint u0)
(define-data-var nonprofit-id-counter uint u0)

;; Transparency levels
(define-constant TRANSPARENCY-ANONYMOUS u1)
(define-constant TRANSPARENCY-PARTIAL u2)
(define-constant TRANSPARENCY-FULL u3)

;; Data maps
(define-map nonprofits
  { nonprofit-id: uint }
  {
    name: (string-ascii 100),
    mission: (string-ascii 500),
    registration-number: (string-ascii 50),
    contact-info: (string-ascii 200),
    verified: bool,
    registered-at: uint,
    owner: principal
  }
)

(define-map donation-programs
  { program-id: uint }
  {
    nonprofit-id: uint,
    name: (string-ascii 100),
    description: (string-ascii 500),
    target-amount: uint,
    raised-amount: uint,
    start-date: uint,
    end-date: uint,
    active: bool,
    created-at: uint
  }
)

(define-map donations
  { donation-id: uint }
  {
    donor: principal,
    program-id: uint,
    amount: uint,
    transparency-level: uint,
    message: (string-ascii 300),
    donation-date: uint,
    allocated: bool,
    receipt-generated: bool
  }
)

(define-map fund-allocations
  { allocation-id: uint }
  {
    donation-id: uint,
    program-id: uint,
    allocated-amount: uint,
    purpose: (string-ascii 200),
    allocation-date: uint,
    allocated-by: principal,
    verified: bool
  }
)

(define-map donor-profiles
  { donor: principal }
  {
    display-name: (string-ascii 50),
    total-donated: uint,
    donation-count: uint,
    preferred-transparency: uint,
    joined-at: uint
  }
)

(define-map program-budgets
  { program-id: uint }
  {
    total-budget: uint,
    allocated-funds: uint,
    spent-funds: uint,
    remaining-funds: uint,
    last-updated: uint
  }
)

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-nonprofit-owner (nonprofit-id uint))
  (match (map-get? nonprofits { nonprofit-id: nonprofit-id })
    nonprofit (is-eq tx-sender (get owner nonprofit))
    false
  )
)

(define-private (nonprofit-exists (nonprofit-id uint))
  (is-some (map-get? nonprofits { nonprofit-id: nonprofit-id }))
)

(define-private (program-exists (program-id uint))
  (is-some (map-get? donation-programs { program-id: program-id }))
)

(define-private (is-valid-transparency-level (level uint))
  (and (>= level TRANSPARENCY-ANONYMOUS) (<= level TRANSPARENCY-FULL))
)

(define-private (update-program-raised-amount (program-id uint) (amount uint))
  (match (map-get? donation-programs { program-id: program-id })
    program
    (map-set donation-programs
      { program-id: program-id }
      (merge program { raised-amount: (+ (get raised-amount program) amount) })
    )
    false
  )
)

;; Public functions

;; Register nonprofit organization
(define-public (register-nonprofit 
    (name (string-ascii 100))
    (mission (string-ascii 500))
    (registration-number (string-ascii 50))
    (contact-info (string-ascii 200))
  )
  (let (
    (new-nonprofit-id (+ (var-get nonprofit-id-counter) u1))
  )
    (asserts! (> (len name) u0) ERR-INVALID-DATA)
    (asserts! (> (len mission) u0) ERR-INVALID-DATA)
    (asserts! (> (len registration-number) u0) ERR-INVALID-DATA)
    
    (map-set nonprofits
      { nonprofit-id: new-nonprofit-id }
      {
        name: name,
        mission: mission,
        registration-number: registration-number,
        contact-info: contact-info,
        verified: false,
        registered-at: burn-block-height,
        owner: tx-sender
      }
    )
    
    (var-set nonprofit-id-counter new-nonprofit-id)
    (ok new-nonprofit-id)
  )
)

;; Verify nonprofit (only contract owner)
(define-public (verify-nonprofit (nonprofit-id uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (nonprofit-exists nonprofit-id) ERR-PROGRAM-NOT-FOUND)
    
    (match (map-get? nonprofits { nonprofit-id: nonprofit-id })
      nonprofit
      (begin
        (map-set nonprofits
          { nonprofit-id: nonprofit-id }
          (merge nonprofit { verified: true })
        )
        (ok true)
      )
      ERR-PROGRAM-NOT-FOUND
    )
  )
)

;; Create donation program
(define-public (create-program
    (nonprofit-id uint)
    (name (string-ascii 100))
    (description (string-ascii 500))
    (target-amount uint)
    (start-date uint)
    (end-date uint)
  )
  (let (
    (new-program-id (+ (var-get program-id-counter) u1))
  )
    (asserts! (nonprofit-exists nonprofit-id) ERR-PROGRAM-NOT-FOUND)
    (asserts! (is-nonprofit-owner nonprofit-id) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-DATA)
    (asserts! (> target-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> end-date start-date) ERR-INVALID-DATA)
    
    (map-set donation-programs
      { program-id: new-program-id }
      {
        nonprofit-id: nonprofit-id,
        name: name,
        description: description,
        target-amount: target-amount,
        raised-amount: u0,
        start-date: start-date,
        end-date: end-date,
        active: true,
        created-at: burn-block-height
      }
    )
    
    (map-set program-budgets
      { program-id: new-program-id }
      {
        total-budget: target-amount,
        allocated-funds: u0,
        spent-funds: u0,
        remaining-funds: target-amount,
        last-updated: burn-block-height
      }
    )
    
    (var-set program-id-counter new-program-id)
    (ok new-program-id)
  )
)

;; Make donation
(define-public (make-donation
    (program-id uint)
    (amount uint)
    (transparency-level uint)
    (message (string-ascii 300))
  )
  (let (
    (new-donation-id (+ (var-get donation-id-counter) u1))
  )
    (asserts! (program-exists program-id) ERR-PROGRAM-NOT-FOUND)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (is-valid-transparency-level transparency-level) ERR-INVALID-DATA)
    
    ;; Transfer tokens to contract (simplified for this example)
    ;; In a real implementation, this would handle STX transfers
    
    (map-set donations
      { donation-id: new-donation-id }
      {
        donor: tx-sender,
        program-id: program-id,
        amount: amount,
        transparency-level: transparency-level,
        message: message,
        donation-date: burn-block-height,
        allocated: false,
        receipt-generated: false
      }
    )
    
    ;; Update program raised amount
    (update-program-raised-amount program-id amount)
    
    ;; Update donor profile
    (match (map-get? donor-profiles { donor: tx-sender })
      profile
      (map-set donor-profiles
        { donor: tx-sender }
        {
          display-name: (get display-name profile),
          total-donated: (+ (get total-donated profile) amount),
          donation-count: (+ (get donation-count profile) u1),
          preferred-transparency: transparency-level,
          joined-at: (get joined-at profile)
        }
      )
      (map-set donor-profiles
        { donor: tx-sender }
        {
          display-name: "Anonymous",
          total-donated: amount,
          donation-count: u1,
          preferred-transparency: transparency-level,
          joined-at: burn-block-height
        }
      )
    )
    
    (var-set donation-id-counter new-donation-id)
    (ok new-donation-id)
  )
)

;; Allocate funds to specific purpose
(define-public (allocate-funds
    (donation-id uint)
    (allocated-amount uint)
    (purpose (string-ascii 200))
  )
  (let (
    (new-allocation-id (+ (var-get allocation-id-counter) u1))
  )
    (match (map-get? donations { donation-id: donation-id })
      donation
      (match (map-get? donation-programs { program-id: (get program-id donation) })
        program
        (begin
          (asserts! (is-nonprofit-owner (get nonprofit-id program)) ERR-NOT-AUTHORIZED)
          (asserts! (<= allocated-amount (get amount donation)) ERR-INVALID-AMOUNT)
          (asserts! (> (len purpose) u0) ERR-INVALID-DATA)
          
          (map-set fund-allocations
            { allocation-id: new-allocation-id }
            {
              donation-id: donation-id,
              program-id: (get program-id donation),
              allocated-amount: allocated-amount,
              purpose: purpose,
              allocation-date: burn-block-height,
              allocated-by: tx-sender,
              verified: false
            }
          )
          
          ;; Mark donation as allocated
          (map-set donations
            { donation-id: donation-id }
            (merge donation { allocated: true })
          )
          
          (var-set allocation-id-counter new-allocation-id)
          (ok new-allocation-id)
        )
        ERR-PROGRAM-NOT-FOUND
      )
      ERR-DONATION-NOT-FOUND
    )
  )
)

;; Generate donation receipt
(define-public (generate-receipt (donation-id uint))
  (match (map-get? donations { donation-id: donation-id })
    donation
    (begin
      (asserts! (is-eq tx-sender (get donor donation)) ERR-NOT-AUTHORIZED)
      
      (map-set donations
        { donation-id: donation-id }
        (merge donation { receipt-generated: true })
      )
      (ok true)
    )
    ERR-DONATION-NOT-FOUND
  )
)

;; Update donor display name
(define-public (update-donor-profile (display-name (string-ascii 50)) (preferred-transparency uint))
  (begin
    (asserts! (> (len display-name) u0) ERR-INVALID-DATA)
    (asserts! (is-valid-transparency-level preferred-transparency) ERR-INVALID-DATA)
    
    (match (map-get? donor-profiles { donor: tx-sender })
      profile
      (begin
        (map-set donor-profiles
          { donor: tx-sender }
          (merge profile {
            display-name: display-name,
            preferred-transparency: preferred-transparency
          })
        )
        (ok true)
      )
      ERR-DONATION-NOT-FOUND
    )
  )
)

;; Read-only functions

;; Get nonprofit details
(define-read-only (get-nonprofit (nonprofit-id uint))
  (map-get? nonprofits { nonprofit-id: nonprofit-id })
)

;; Get program details
(define-read-only (get-program (program-id uint))
  (map-get? donation-programs { program-id: program-id })
)

;; Get donation details
(define-read-only (get-donation (donation-id uint))
  (map-get? donations { donation-id: donation-id })
)

;; Get allocation details
(define-read-only (get-allocation (allocation-id uint))
  (map-get? fund-allocations { allocation-id: allocation-id })
)

;; Get donor profile
(define-read-only (get-donor-profile (donor principal))
  (map-get? donor-profiles { donor: donor })
)

;; Get program budget
(define-read-only (get-program-budget (program-id uint))
  (map-get? program-budgets { program-id: program-id })
)

;; Get current counters
(define-read-only (get-counters)
  {
    nonprofits: (var-get nonprofit-id-counter),
    programs: (var-get program-id-counter),
    donations: (var-get donation-id-counter),
    allocations: (var-get allocation-id-counter)
  }
)
