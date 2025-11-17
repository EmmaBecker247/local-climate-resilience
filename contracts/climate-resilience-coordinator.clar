;; Climate Resilience Coordinator
;; Manages community climate vulnerability assessment and adaptation planning

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-project-inactive (err u105))
(define-constant err-insufficient-resources (err u106))

;; Data Variables
(define-data-var assessment-nonce uint u0)
(define-data-var project-nonce uint u0)
(define-data-var impact-nonce uint u0)
(define-data-var min-approval-threshold uint u3)

;; Data Maps
(define-map vulnerability-assessments
    uint
    {
        community: (string-ascii 100),
        assessor: principal,
        risk-level: (string-ascii 20),
        vulnerabilities: (string-ascii 500),
        created-at: uint,
        approved: bool,
        approval-count: uint
    }
)

(define-map adaptation-projects
    uint
    {
        title: (string-ascii 200),
        coordinator: principal,
        assessment-id: uint,
        status: (string-ascii 20),
        resources-required: uint,
        resources-allocated: uint,
        volunteers-needed: uint,
        volunteers-registered: uint,
        started-at: uint,
        completed-at: (optional uint),
        impact-score: uint
    }
)

(define-map climate-impacts
    uint
    {
        project-id: uint,
        reporter: principal,
        impact-type: (string-ascii 50),
        severity: uint,
        description: (string-ascii 300),
        reported-at: uint,
        verified: bool
    }
)

(define-map project-volunteers
    {project-id: uint, volunteer: principal}
    {
        registered-at: uint,
        hours-contributed: uint,
        role: (string-ascii 50)
    }
)

(define-map resource-contributions
    {project-id: uint, contributor: principal}
    {
        amount: uint,
        contributed-at: uint
    }
)

(define-map assessment-approvals
    {assessment-id: uint, approver: principal}
    {approved-at: uint}
)

(define-map community-coordinators
    principal
    {
        name: (string-ascii 100),
        community: (string-ascii 100),
        projects-coordinated: uint,
        registered-at: uint,
        verified: bool
    }
)

;; Read-only functions
(define-read-only (get-assessment (assessment-id uint))
    (map-get? vulnerability-assessments assessment-id)
)

(define-read-only (get-project (project-id uint))
    (map-get? adaptation-projects project-id)
)

(define-read-only (get-impact (impact-id uint))
    (map-get? climate-impacts impact-id)
)

(define-read-only (get-volunteer-info (project-id uint) (volunteer principal))
    (map-get? project-volunteers {project-id: project-id, volunteer: volunteer})
)

(define-read-only (get-contribution (project-id uint) (contributor principal))
    (map-get? resource-contributions {project-id: project-id, contributor: contributor})
)

(define-read-only (get-coordinator (coordinator-address principal))
    (map-get? community-coordinators coordinator-address)
)

(define-read-only (get-assessment-nonce)
    (ok (var-get assessment-nonce))
)

(define-read-only (get-project-nonce)
    (ok (var-get project-nonce))
)

(define-read-only (get-impact-nonce)
    (ok (var-get impact-nonce))
)

(define-read-only (has-approved-assessment (assessment-id uint) (approver principal))
    (is-some (map-get? assessment-approvals {assessment-id: assessment-id, approver: approver}))
)

;; Public functions

;; Register as a community coordinator
(define-public (register-coordinator (name (string-ascii 100)) (community (string-ascii 100)))
    (let
        (
            (caller tx-sender)
        )
        (asserts! (is-none (map-get? community-coordinators caller)) err-already-exists)
        (asserts! (> (len name) u0) err-invalid-input)
        (asserts! (> (len community) u0) err-invalid-input)
        
        (map-set community-coordinators caller {
            name: name,
            community: community,
            projects-coordinated: u0,
            registered-at: stacks-block-height,
            verified: false
        })
        (ok true)
    )
)

;; Create vulnerability assessment
(define-public (create-assessment 
    (community (string-ascii 100))
    (risk-level (string-ascii 20))
    (vulnerabilities (string-ascii 500)))
    (let
        (
            (caller tx-sender)
            (assessment-id (var-get assessment-nonce))
        )
        (asserts! (> (len community) u0) err-invalid-input)
        (asserts! (> (len risk-level) u0) err-invalid-input)
        (asserts! (> (len vulnerabilities) u0) err-invalid-input)
        
        (map-set vulnerability-assessments assessment-id {
            community: community,
            assessor: caller,
            risk-level: risk-level,
            vulnerabilities: vulnerabilities,
            created-at: stacks-block-height,
            approved: false,
            approval-count: u0
        })
        
        (var-set assessment-nonce (+ assessment-id u1))
        (ok assessment-id)
    )
)

;; Approve vulnerability assessment
(define-public (approve-assessment (assessment-id uint))
    (let
        (
            (caller tx-sender)
            (assessment (unwrap! (map-get? vulnerability-assessments assessment-id) err-not-found))
        )
        (asserts! (not (is-eq caller (get assessor assessment))) err-unauthorized)
        (asserts! (is-none (map-get? assessment-approvals {assessment-id: assessment-id, approver: caller})) err-already-exists)
        
        (map-set assessment-approvals
            {assessment-id: assessment-id, approver: caller}
            {approved-at: stacks-block-height}
        )
        
        (let
            ((new-approval-count (+ (get approval-count assessment) u1)))
            (map-set vulnerability-assessments assessment-id
                (merge assessment {
                    approval-count: new-approval-count,
                    approved: (>= new-approval-count (var-get min-approval-threshold))
                })
            )
        )
        (ok true)
    )
)

;; Create adaptation project
(define-public (create-project
    (title (string-ascii 200))
    (assessment-id uint)
    (resources-required uint)
    (volunteers-needed uint))
    (let
        (
            (caller tx-sender)
            (coordinator-data (unwrap! (map-get? community-coordinators caller) err-unauthorized))
            (project-id (var-get project-nonce))
        )
        (asserts! (> (len title) u0) err-invalid-input)
        (asserts! (is-some (map-get? vulnerability-assessments assessment-id)) err-not-found)
        
        (map-set adaptation-projects project-id {
            title: title,
            coordinator: caller,
            assessment-id: assessment-id,
            status: "planning",
            resources-required: resources-required,
            resources-allocated: u0,
            volunteers-needed: volunteers-needed,
            volunteers-registered: u0,
            started-at: stacks-block-height,
            completed-at: none,
            impact-score: u0
        })
        
        (map-set community-coordinators caller
            (merge coordinator-data {projects-coordinated: (+ (get projects-coordinated coordinator-data) u1)})
        )
        
        (var-set project-nonce (+ project-id u1))
        (ok project-id)
    )
)

;; Register as project volunteer
(define-public (register-volunteer (project-id uint) (role (string-ascii 50)))
    (let
        (
            (caller tx-sender)
            (project (unwrap! (map-get? adaptation-projects project-id) err-not-found))
        )
        (asserts! (is-none (map-get? project-volunteers {project-id: project-id, volunteer: caller})) err-already-exists)
        (asserts! (> (len role) u0) err-invalid-input)
        
        (map-set project-volunteers
            {project-id: project-id, volunteer: caller}
            {
                registered-at: stacks-block-height,
                hours-contributed: u0,
                role: role
            }
        )
        
        (map-set adaptation-projects project-id
            (merge project {volunteers-registered: (+ (get volunteers-registered project) u1)})
        )
        (ok true)
    )
)

;; Log volunteer hours
(define-public (log-volunteer-hours (project-id uint) (hours uint))
    (let
        (
            (caller tx-sender)
            (volunteer-data (unwrap! (map-get? project-volunteers {project-id: project-id, volunteer: caller}) err-not-found))
        )
        (asserts! (> hours u0) err-invalid-input)
        
        (map-set project-volunteers
            {project-id: project-id, volunteer: caller}
            (merge volunteer-data {hours-contributed: (+ (get hours-contributed volunteer-data) hours)})
        )
        (ok true)
    )
)

;; Contribute resources to project
(define-public (contribute-resources (project-id uint) (amount uint))
    (let
        (
            (caller tx-sender)
            (project (unwrap! (map-get? adaptation-projects project-id) err-not-found))
            (existing-contribution (map-get? resource-contributions {project-id: project-id, contributor: caller}))
        )
        (asserts! (> amount u0) err-invalid-input)
        
        (match existing-contribution
            contribution
            (map-set resource-contributions
                {project-id: project-id, contributor: caller}
                (merge contribution {amount: (+ (get amount contribution) amount)})
            )
            (map-set resource-contributions
                {project-id: project-id, contributor: caller}
                {amount: amount, contributed-at: stacks-block-height}
            )
        )
        
        (map-set adaptation-projects project-id
            (merge project {resources-allocated: (+ (get resources-allocated project) amount)})
        )
        (ok true)
    )
)

;; Update project status
(define-public (update-project-status (project-id uint) (new-status (string-ascii 20)))
    (let
        (
            (caller tx-sender)
            (project (unwrap! (map-get? adaptation-projects project-id) err-not-found))
        )
        (asserts! (is-eq caller (get coordinator project)) err-unauthorized)
        (asserts! (> (len new-status) u0) err-invalid-input)
        
        (map-set adaptation-projects project-id
            (merge project {
                status: new-status,
                completed-at: (if (is-eq new-status "completed") (some stacks-block-height) none)
            })
        )
        (ok true)
    )
)

;; Report climate impact
(define-public (report-impact
    (project-id uint)
    (impact-type (string-ascii 50))
    (severity uint)
    (description (string-ascii 300)))
    (let
        (
            (caller tx-sender)
            (impact-id (var-get impact-nonce))
        )
        (asserts! (is-some (map-get? adaptation-projects project-id)) err-not-found)
        (asserts! (> (len impact-type) u0) err-invalid-input)
        (asserts! (> (len description) u0) err-invalid-input)
        (asserts! (<= severity u10) err-invalid-input)
        
        (map-set climate-impacts impact-id {
            project-id: project-id,
            reporter: caller,
            impact-type: impact-type,
            severity: severity,
            description: description,
            reported-at: stacks-block-height,
            verified: false
        })
        
        (var-set impact-nonce (+ impact-id u1))
        (ok impact-id)
    )
)

;; Verify climate impact
(define-public (verify-impact (impact-id uint))
    (let
        (
            (impact (unwrap! (map-get? climate-impacts impact-id) err-not-found))
            (project (unwrap! (map-get? adaptation-projects (get project-id impact)) err-not-found))
        )
        (asserts! (is-eq tx-sender (get coordinator project)) err-unauthorized)
        
        (map-set climate-impacts impact-id
            (merge impact {verified: true})
        )
        (ok true)
    )
)

;; Update project impact score
(define-public (update-impact-score (project-id uint) (score uint))
    (let
        (
            (caller tx-sender)
            (project (unwrap! (map-get? adaptation-projects project-id) err-not-found))
        )
        (asserts! (is-eq caller (get coordinator project)) err-unauthorized)
        (asserts! (<= score u100) err-invalid-input)
        
        (map-set adaptation-projects project-id
            (merge project {impact-score: score})
        )
        (ok true)
    )
)

;; Update approval threshold (owner only)
(define-public (update-approval-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> new-threshold u0) err-invalid-input)
        (var-set min-approval-threshold new-threshold)
        (ok true)
    )
)

