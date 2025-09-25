;; Disaster Relief Coordination Smart Contract - Relief Coordinator
;; Comprehensive disaster relief management with multi-agency coordination

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u1))
(define-constant ERR_EMERGENCY_NOT_FOUND (err u2))
(define-constant ERR_RESOURCE_NOT_FOUND (err u3))
(define-constant ERR_VOLUNTEER_NOT_FOUND (err u4))
(define-constant ERR_BENEFICIARY_NOT_FOUND (err u5))
(define-constant ERR_INSUFFICIENT_FUNDS (err u6))
(define-constant ERR_INVALID_EMERGENCY_LEVEL (err u7))
(define-constant ERR_EMERGENCY_ALREADY_CLOSED (err u8))
(define-constant ERR_INVALID_ALLOCATION (err u9))
(define-constant ERR_DUPLICATE_REGISTRATION (err u10))

;; Data Variables
(define-data-var next-emergency-id uint u1)
(define-data-var next-resource-id uint u1)
(define-data-var next-volunteer-id uint u1)
(define-data-var next-beneficiary-id uint u1)
(define-data-var next-donation-id uint u1)
(define-data-var total-funds-available uint u0)
(define-data-var emergency-response-threshold uint u3) ;; Level 3 and above trigger full response

;; Data Maps
(define-map EmergencySituations
  { emergency-id: uint }
  {
    declaring-authority: principal,
    emergency-type: (string-ascii 32), ;; natural-disaster, humanitarian-crisis, pandemic, conflict
    severity-level: uint, ;; 1-5 scale (1=minor, 5=catastrophic)
    affected-area: (string-ascii 128), ;; Geographic description
    coordinates: (string-ascii 64), ;; Latitude/Longitude
    declaration-date: uint,
    estimated-affected-population: uint,
    status: (string-ascii 16), ;; active, monitoring, resolved, closed
    resource-allocation: uint, ;; STX amount allocated
    lead-agency: principal,
    priority-level: uint, ;; 1-3 (1=highest priority)
    description: (string-ascii 512),
    contact-info: (string-ascii 128)
  }
)

(define-map EmergencyResources
  { resource-id: uint }
  {
    resource-type: (string-ascii 64), ;; medical-supplies, food, water, shelter, equipment
    resource-name: (string-ascii 128),
    quantity-available: uint,
    quantity-allocated: uint,
    unit-type: (string-ascii 32), ;; tons, liters, units, people
    expiry-date: uint,
    storage-location: (string-ascii 128),
    managing-organization: principal,
    cost-per-unit: uint, ;; In cents
    emergency-id: uint,
    allocation-status: (string-ascii 16), ;; available, allocated, deployed, consumed
    quality-status: (string-ascii 16), ;; good, acceptable, expired, damaged
    supplier-info: (string-ascii 128)
  }
)

(define-map Volunteers
  { volunteer-id: uint }
  {
    volunteer-address: principal,
    name: (string-ascii 128),
    skills: (list 5 (string-ascii 64)), ;; medical, logistics, communication, rescue, technical
    availability-status: (string-ascii 16), ;; available, assigned, unavailable
    current-assignment: uint, ;; emergency-id
    certification-level: uint, ;; 1-5 skill level
    contact-info: (string-ascii 128),
    emergency-contact: (string-ascii 128),
    registration-date: uint,
    total-hours-served: uint,
    background-verified: bool,
    languages-spoken: (list 3 (string-ascii 32))
  }
)

(define-map Beneficiaries
  { beneficiary-id: uint }
  {
    registering-authority: principal,
    family-size: uint,
    location: (string-ascii 128),
    emergency-id: uint,
    needs-assessment: (list 5 (string-ascii 64)), ;; food, water, shelter, medical, clothing
    priority-level: uint, ;; 1-3 (1=critical, 2=high, 3=normal)
    aid-received: (list 10 uint), ;; List of resource-ids received
    registration-date: uint,
    last-contact-date: uint,
    recovery-status: (string-ascii 16), ;; critical, stable, recovering, self-sufficient
    special-requirements: (string-ascii 256),
    contact-method: (string-ascii 64)
  }
)

(define-map Donations
  { donation-id: uint }
  {
    donor: principal,
    amount: uint, ;; In microSTX
    donation-date: uint,
    target-emergency: uint,
    donation-type: (string-ascii 32), ;; monetary, in-kind, services
    donor-category: (string-ascii 32), ;; individual, corporation, government, ngo
    allocated: bool,
    allocation-date: uint,
    impact-report-sent: bool,
    donor-recognition: bool,
    tax-deductible: bool
  }
)

(define-map ResourceAllocations
  { emergency-id: uint, resource-id: uint }
  {
    allocated-quantity: uint,
    allocation-date: uint,
    allocated-by: principal,
    target-beneficiaries: uint, ;; Number of people/families to serve
    deployment-date: uint,
    deployment-status: (string-ascii 16), ;; pending, in-transit, delivered, distributed
    distribution-location: (string-ascii 128),
    responsible-volunteer: uint,
    tracking-number: (string-ascii 64)
  }
)

(define-map AuthorizedAgencies
  { agency-address: principal }
  {
    agency-name: (string-ascii 128),
    agency-type: (string-ascii 32), ;; government, ngo, international, corporate
    authorization-level: uint, ;; 1-3 (1=full authority, 2=regional, 3=local)
    contact-person: (string-ascii 128),
    authorization-date: uint,
    active-status: bool,
    specialization: (string-ascii 64), ;; medical, logistics, communications, search-rescue
    coverage-area: (string-ascii 128)
  }
)

;; Private Functions
(define-private (is-authorized-agency (caller principal))
  (match (map-get? AuthorizedAgencies { agency-address: caller })
    agency-data (get active-status agency-data)
    false
  )
)

(define-private (calculate-resource-priority (emergency-level uint) (beneficiary-priority uint))
  ;; Higher emergency level and higher beneficiary priority = lower priority number (higher actual priority)
  (+ (* (- u6 emergency-level) u10) (- u4 beneficiary-priority))
)

(define-private (is-emergency-active (emergency-id uint))
  (match (map-get? EmergencySituations { emergency-id: emergency-id })
    emergency-data (is-eq (get status emergency-data) "active")
    false
  )
)

(define-private (update-total-funds (amount uint) (operation (string-ascii 8)))
  (if (is-eq operation "add")
    (var-set total-funds-available (+ (var-get total-funds-available) amount))
    (var-set total-funds-available (- (var-get total-funds-available) amount))
  )
)

;; Public Functions

;; Emergency Management Functions
(define-public (declare-emergency
  (emergency-type (string-ascii 32))
  (severity-level uint)
  (affected-area (string-ascii 128))
  (coordinates (string-ascii 64))
  (estimated-affected-population uint)
  (description (string-ascii 512))
  (contact-info (string-ascii 128))
)
  (let (
    (emergency-id (var-get next-emergency-id))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-authorized-agency tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (and (>= severity-level u1) (<= severity-level u5)) ERR_INVALID_EMERGENCY_LEVEL)
    
    (map-set EmergencySituations
      { emergency-id: emergency-id }
      {
        declaring-authority: tx-sender,
        emergency-type: emergency-type,
        severity-level: severity-level,
        affected-area: affected-area,
        coordinates: coordinates,
        declaration-date: current-time,
        estimated-affected-population: estimated-affected-population,
        status: "active",
        resource-allocation: u0,
        lead-agency: tx-sender,
        priority-level: (if (>= severity-level (var-get emergency-response-threshold)) u1 u2),
        description: description,
        contact-info: contact-info
      }
    )
    (var-set next-emergency-id (+ emergency-id u1))
    (ok emergency-id)
  )
)

;; Resource Management Functions
(define-public (add-resource
  (resource-type (string-ascii 64))
  (resource-name (string-ascii 128))
  (quantity-available uint)
  (unit-type (string-ascii 32))
  (expiry-date uint)
  (storage-location (string-ascii 128))
  (cost-per-unit uint)
  (supplier-info (string-ascii 128))
)
  (let (
    (resource-id (var-get next-resource-id))
  )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-authorized-agency tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (> quantity-available u0) ERR_INVALID_ALLOCATION)
    
    (map-set EmergencyResources
      { resource-id: resource-id }
      {
        resource-type: resource-type,
        resource-name: resource-name,
        quantity-available: quantity-available,
        quantity-allocated: u0,
        unit-type: unit-type,
        expiry-date: expiry-date,
        storage-location: storage-location,
        managing-organization: tx-sender,
        cost-per-unit: cost-per-unit,
        emergency-id: u0, ;; Not yet allocated to specific emergency
        allocation-status: "available",
        quality-status: "good",
        supplier-info: supplier-info
      }
    )
    (var-set next-resource-id (+ resource-id u1))
    (ok resource-id)
  )
)

;; Allocate Resource to Emergency
(define-public (allocate-resource
  (resource-id uint)
  (emergency-id uint)
  (allocated-quantity uint)
  (target-beneficiaries uint)
  (distribution-location (string-ascii 128))
)
  (let (
    (resource-data (unwrap! (map-get? EmergencyResources { resource-id: resource-id }) ERR_RESOURCE_NOT_FOUND))
    (emergency-data (unwrap! (map-get? EmergencySituations { emergency-id: emergency-id }) ERR_EMERGENCY_NOT_FOUND))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (available-quantity (- (get quantity-available resource-data) (get quantity-allocated resource-data)))
  )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-authorized-agency tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (is-emergency-active emergency-id) ERR_EMERGENCY_ALREADY_CLOSED)
    (asserts! (<= allocated-quantity available-quantity) ERR_INVALID_ALLOCATION)
    
    ;; Update resource allocation
    (map-set EmergencyResources
      { resource-id: resource-id }
      (merge resource-data {
        quantity-allocated: (+ (get quantity-allocated resource-data) allocated-quantity),
        emergency-id: emergency-id,
        allocation-status: "allocated"
      })
    )
    
    ;; Record allocation details
    (map-set ResourceAllocations
      { emergency-id: emergency-id, resource-id: resource-id }
      {
        allocated-quantity: allocated-quantity,
        allocation-date: current-time,
        allocated-by: tx-sender,
        target-beneficiaries: target-beneficiaries,
        deployment-date: u0,
        deployment-status: "pending",
        distribution-location: distribution-location,
        responsible-volunteer: u0,
        tracking-number: "TBD"
      }
    )
    (ok true)
  )
)

;; Volunteer Management Functions
(define-public (register-volunteer
  (name (string-ascii 128))
  (skills (list 5 (string-ascii 64)))
  (contact-info (string-ascii 128))
  (emergency-contact (string-ascii 128))
  (languages-spoken (list 3 (string-ascii 32)))
)
  (let (
    (volunteer-id (var-get next-volunteer-id))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (map-set Volunteers
      { volunteer-id: volunteer-id }
      {
        volunteer-address: tx-sender,
        name: name,
        skills: skills,
        availability-status: "available",
        current-assignment: u0,
        certification-level: u1, ;; Default basic level
        contact-info: contact-info,
        emergency-contact: emergency-contact,
        registration-date: current-time,
        total-hours-served: u0,
        background-verified: false,
        languages-spoken: languages-spoken
      }
    )
    (var-set next-volunteer-id (+ volunteer-id u1))
    (ok volunteer-id)
  )
)

;; Assign Volunteer to Emergency
(define-public (assign-volunteer (volunteer-id uint) (emergency-id uint))
  (let (
    (volunteer-data (unwrap! (map-get? Volunteers { volunteer-id: volunteer-id }) ERR_VOLUNTEER_NOT_FOUND))
    (emergency-data (unwrap! (map-get? EmergencySituations { emergency-id: emergency-id }) ERR_EMERGENCY_NOT_FOUND))
  )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-authorized-agency tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (is-emergency-active emergency-id) ERR_EMERGENCY_ALREADY_CLOSED)
    (asserts! (is-eq (get availability-status volunteer-data) "available") ERR_INVALID_ALLOCATION)
    
    (map-set Volunteers
      { volunteer-id: volunteer-id }
      (merge volunteer-data {
        availability-status: "assigned",
        current-assignment: emergency-id
      })
    )
    (ok true)
  )
)

;; Beneficiary Management Functions
(define-public (register-beneficiary
  (family-size uint)
  (location (string-ascii 128))
  (emergency-id uint)
  (needs-assessment (list 5 (string-ascii 64)))
  (priority-level uint)
  (special-requirements (string-ascii 256))
  (contact-method (string-ascii 64))
)
  (let (
    (beneficiary-id (var-get next-beneficiary-id))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-authorized-agency tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (and (>= priority-level u1) (<= priority-level u3)) ERR_INVALID_ALLOCATION)
    
    (map-set Beneficiaries
      { beneficiary-id: beneficiary-id }
      {
        registering-authority: tx-sender,
        family-size: family-size,
        location: location,
        emergency-id: emergency-id,
        needs-assessment: needs-assessment,
        priority-level: priority-level,
        aid-received: (list),
        registration-date: current-time,
        last-contact-date: current-time,
        recovery-status: "critical",
        special-requirements: special-requirements,
        contact-method: contact-method
      }
    )
    (var-set next-beneficiary-id (+ beneficiary-id u1))
    (ok beneficiary-id)
  )
)

;; Financial Management Functions
(define-public (record-donation
  (amount uint)
  (target-emergency uint)
  (donation-type (string-ascii 32))
  (donor-category (string-ascii 32))
)
  (let (
    (donation-id (var-get next-donation-id))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (asserts! (> amount u0) ERR_INSUFFICIENT_FUNDS)
    
    ;; Transfer funds to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set Donations
      { donation-id: donation-id }
      {
        donor: tx-sender,
        amount: amount,
        donation-date: current-time,
        target-emergency: target-emergency,
        donation-type: donation-type,
        donor-category: donor-category,
        allocated: false,
        allocation-date: u0,
        impact-report-sent: false,
        donor-recognition: true,
        tax-deductible: true
      }
    )
    
    (update-total-funds amount "add")
    (var-set next-donation-id (+ donation-id u1))
    (ok donation-id)
  )
)

;; Authorize Relief Agency
(define-public (authorize-agency
  (agency-address principal)
  (agency-name (string-ascii 128))
  (agency-type (string-ascii 32))
  (authorization-level uint)
  (specialization (string-ascii 64))
  (coverage-area (string-ascii 128))
)
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (>= authorization-level u1) (<= authorization-level u3)) ERR_INVALID_ALLOCATION)
    
    (map-set AuthorizedAgencies
      { agency-address: agency-address }
      {
        agency-name: agency-name,
        agency-type: agency-type,
        authorization-level: authorization-level,
        contact-person: "",
        authorization-date: current-time,
        active-status: true,
        specialization: specialization,
        coverage-area: coverage-area
      }
    )
    (ok true)
  )
)

;; Update Emergency Status
(define-public (update-emergency-status (emergency-id uint) (new-status (string-ascii 16)))
  (let (
    (emergency-data (unwrap! (map-get? EmergencySituations { emergency-id: emergency-id }) ERR_EMERGENCY_NOT_FOUND))
  )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender (get lead-agency emergency-data))) ERR_UNAUTHORIZED)
    
    (map-set EmergencySituations
      { emergency-id: emergency-id }
      (merge emergency-data { status: new-status })
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get Emergency Information
(define-read-only (get-emergency-info (emergency-id uint))
  (map-get? EmergencySituations { emergency-id: emergency-id })
)

;; Get Resource Information
(define-read-only (get-resource-info (resource-id uint))
  (map-get? EmergencyResources { resource-id: resource-id })
)

;; Get Volunteer Information
(define-read-only (get-volunteer-info (volunteer-id uint))
  (map-get? Volunteers { volunteer-id: volunteer-id })
)

;; Get Beneficiary Information
(define-read-only (get-beneficiary-info (beneficiary-id uint))
  (map-get? Beneficiaries { beneficiary-id: beneficiary-id })
)

;; Get Donation Information
(define-read-only (get-donation-info (donation-id uint))
  (map-get? Donations { donation-id: donation-id })
)

;; Get Agency Authorization Status
(define-read-only (get-agency-info (agency-address principal))
  (map-get? AuthorizedAgencies { agency-address: agency-address })
)

;; Get Resource Allocation
(define-read-only (get-resource-allocation (emergency-id uint) (resource-id uint))
  (map-get? ResourceAllocations { emergency-id: emergency-id, resource-id: resource-id })
)

;; Get Total Available Funds
(define-read-only (get-total-funds)
  (var-get total-funds-available)
)

;; Get Emergency Count
(define-read-only (get-emergency-count)
  (- (var-get next-emergency-id) u1)
)

;; Get Resource Count
(define-read-only (get-resource-count)
  (- (var-get next-resource-id) u1)
)

;; Get Volunteer Count
(define-read-only (get-volunteer-count)
  (- (var-get next-volunteer-id) u1)
)

;; Get Beneficiary Count
(define-read-only (get-beneficiary-count)
  (- (var-get next-beneficiary-id) u1)
)


;; title: relief-coordinator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

