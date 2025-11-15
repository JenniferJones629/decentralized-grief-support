;; Grief Support Coordinator
;; Manages grief counselor verification, support groups, resources, and community healing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-capacity-full (err u105))
(define-constant err-invalid-input (err u106))

;; Data Variables
(define-data-var counselor-counter uint u0)
(define-data-var group-counter uint u0)
(define-data-var resource-counter uint u0)
(define-data-var memorial-counter uint u0)
(define-data-var session-counter uint u0)

;; Data Maps
;; Grief Counselors
(define-map grief-counselors
    uint
    {
        counselor: principal,
        specialization: (string-ascii 100),
        credentials: (string-ascii 200),
        availability-status: (string-ascii 20),
        session-count: uint,
        rating-sum: uint,
        rating-count: uint,
        verified: bool,
        joined-at: uint
    }
)

;; Counselor by Principal
(define-map principal-to-counselor principal uint)

;; Client Sessions
(define-map client-sessions
    uint
    {
        client: principal,
        counselor-id: uint,
        session-date: uint,
        session-type: (string-ascii 50),
        status: (string-ascii 20),
        notes-hash: (string-ascii 64),
        completed: bool,
        created-at: uint
    }
)

;; Support Groups
(define-map support-groups
    uint
    {
        name: (string-ascii 200),
        facilitator: principal,
        group-type: (string-ascii 100),
        meeting-schedule: (string-ascii 100),
        capacity: uint,
        member-count: uint,
        privacy-level: (string-ascii 20),
        status: (string-ascii 20),
        description: (string-utf8 500),
        created-at: uint
    }
)

;; Group Memberships
(define-map group-memberships
    { group-id: uint, member: principal }
    {
        joined-at: uint,
        participation-count: uint,
        anonymous: bool,
        active: bool
    }
)

;; Bereavement Resources
(define-map bereavement-resources
    uint
    {
        title: (string-ascii 200),
        resource-type: (string-ascii 50),
        content-url: (string-ascii 200),
        description: (string-utf8 500),
        category: (string-ascii 50),
        contributed-by: principal,
        helpful-count: uint,
        verified: bool,
        created-at: uint
    }
)

;; Memorial Services
(define-map memorial-services
    uint
    {
        title: (string-ascii 200),
        organizer: principal,
        service-date: uint,
        location: (string-ascii 100),
        description: (string-utf8 500),
        privacy-level: (string-ascii 20),
        attendee-count: uint,
        status: (string-ascii 20),
        created-at: uint
    }
)

;; Progress Tracking (Private)
(define-map grief-progress
    principal
    {
        milestones-achieved: uint,
        check-ins-completed: uint,
        sessions-attended: uint,
        groups-joined: uint,
        last-check-in: uint,
        support-level: (string-ascii 20)
    }
)

;; Resource Helpfulness
(define-map resource-helpful
    { resource-id: uint, user: principal }
    bool
)

;; Counselor Verifiers
(define-map verifiers principal bool)

;; Family Support Connections
(define-map family-support
    { supporter: principal, supported: principal }
    {
        relationship: (string-ascii 50),
        connected-at: uint,
        active: bool
    }
)

;; Public Functions

;; Counselor Management
(define-public (register-counselor
    (specialization (string-ascii 100))
    (credentials (string-ascii 200)))
    (let
        ((counselor-id (+ (var-get counselor-counter) u1))
         (existing-id (map-get? principal-to-counselor tx-sender)))
        (asserts! (is-none existing-id) err-already-exists)
        (asserts! (> (len specialization) u0) err-invalid-input)
        (map-set grief-counselors counselor-id {
            counselor: tx-sender,
            specialization: specialization,
            credentials: credentials,
            availability-status: "pending",
            session-count: u0,
            rating-sum: u0,
            rating-count: u0,
            verified: false,
            joined-at: stacks-block-height
        })
        (map-set principal-to-counselor tx-sender counselor-id)
        (var-set counselor-counter counselor-id)
        (ok counselor-id)
    )
)

(define-public (verify-counselor (counselor-id uint))
    (let
        ((counselor (unwrap! (map-get? grief-counselors counselor-id) err-not-found)))
        (asserts! (is-verifier tx-sender) err-unauthorized)
        (map-set grief-counselors counselor-id 
            (merge counselor { verified: true, availability-status: "available" }))
        (ok true)
    )
)

(define-public (update-availability (status (string-ascii 20)))
    (let
        ((counselor-id (unwrap! (map-get? principal-to-counselor tx-sender) err-not-found))
         (counselor (unwrap! (map-get? grief-counselors counselor-id) err-not-found)))
        (asserts! (get verified counselor) err-unauthorized)
        (map-set grief-counselors counselor-id 
            (merge counselor { availability-status: status }))
        (ok true)
    )
)

;; Session Management
(define-public (book-session
    (counselor-id uint)
    (session-date uint)
    (session-type (string-ascii 50)))
    (let
        ((session-id (+ (var-get session-counter) u1))
         (counselor (unwrap! (map-get? grief-counselors counselor-id) err-not-found)))
        (asserts! (get verified counselor) err-unauthorized)
        (asserts! (is-eq (get availability-status counselor) "available") err-invalid-status)
        (map-set client-sessions session-id {
            client: tx-sender,
            counselor-id: counselor-id,
            session-date: session-date,
            session-type: session-type,
            status: "scheduled",
            notes-hash: "",
            completed: false,
            created-at: stacks-block-height
        })
        (var-set session-counter session-id)
        (update-client-progress tx-sender)
        (ok session-id)
    )
)

(define-public (complete-session 
    (session-id uint)
    (notes-hash (string-ascii 64)))
    (let
        ((session (unwrap! (map-get? client-sessions session-id) err-not-found))
         (counselor-id (get counselor-id session))
         (counselor (unwrap! (map-get? grief-counselors counselor-id) err-not-found)))
        (asserts! (is-eq (get counselor counselor) tx-sender) err-unauthorized)
        (map-set client-sessions session-id 
            (merge session { 
                status: "completed",
                notes-hash: notes-hash,
                completed: true 
            }))
        (map-set grief-counselors counselor-id 
            (merge counselor { session-count: (+ (get session-count counselor) u1) }))
        (ok true)
    )
)

(define-public (rate-counselor (counselor-id uint) (rating uint))
    (let
        ((counselor (unwrap! (map-get? grief-counselors counselor-id) err-not-found)))
        (asserts! (<= rating u5) err-invalid-input)
        (asserts! (>= rating u1) err-invalid-input)
        (map-set grief-counselors counselor-id 
            (merge counselor { 
                rating-sum: (+ (get rating-sum counselor) rating),
                rating-count: (+ (get rating-count counselor) u1)
            }))
        (ok true)
    )
)

;; Support Group Management
(define-public (create-support-group
    (name (string-ascii 200))
    (group-type (string-ascii 100))
    (meeting-schedule (string-ascii 100))
    (capacity uint)
    (privacy-level (string-ascii 20))
    (description (string-utf8 500)))
    (let
        ((group-id (+ (var-get group-counter) u1)))
        (asserts! (> (len name) u0) err-invalid-input)
        (asserts! (> capacity u0) err-invalid-input)
        (map-set support-groups group-id {
            name: name,
            facilitator: tx-sender,
            group-type: group-type,
            meeting-schedule: meeting-schedule,
            capacity: capacity,
            member-count: u0,
            privacy-level: privacy-level,
            status: "active",
            description: description,
            created-at: stacks-block-height
        })
        (var-set group-counter group-id)
        (ok group-id)
    )
)

(define-public (join-support-group (group-id uint) (anonymous bool))
    (let
        ((group (unwrap! (map-get? support-groups group-id) err-not-found))
         (existing-membership (map-get? group-memberships { group-id: group-id, member: tx-sender })))
        (asserts! (is-none existing-membership) err-already-exists)
        (asserts! (< (get member-count group) (get capacity group)) err-capacity-full)
        (asserts! (is-eq (get status group) "active") err-invalid-status)
        (map-set group-memberships 
            { group-id: group-id, member: tx-sender }
            {
                joined-at: stacks-block-height,
                participation-count: u0,
                anonymous: anonymous,
                active: true
            })
        (map-set support-groups group-id 
            (merge group { member-count: (+ (get member-count group) u1) }))
        (update-group-joined tx-sender)
        (ok true)
    )
)

(define-public (record-group-participation (group-id uint) (member principal))
    (let
        ((group (unwrap! (map-get? support-groups group-id) err-not-found))
         (membership (unwrap! (map-get? group-memberships { group-id: group-id, member: member }) err-not-found)))
        (asserts! (is-eq (get facilitator group) tx-sender) err-unauthorized)
        (map-set group-memberships 
            { group-id: group-id, member: member }
            (merge membership { 
                participation-count: (+ (get participation-count membership) u1)
            }))
        (ok true)
    )
)

(define-public (leave-support-group (group-id uint))
    (let
        ((group (unwrap! (map-get? support-groups group-id) err-not-found))
         (membership (unwrap! (map-get? group-memberships { group-id: group-id, member: tx-sender }) err-not-found)))
        (asserts! (get active membership) err-invalid-status)
        (map-set group-memberships 
            { group-id: group-id, member: tx-sender }
            (merge membership { active: false }))
        (map-set support-groups group-id 
            (merge group { member-count: (- (get member-count group) u1) }))
        (ok true)
    )
)

;; Resource Management
(define-public (contribute-resource
    (title (string-ascii 200))
    (resource-type (string-ascii 50))
    (content-url (string-ascii 200))
    (description (string-utf8 500))
    (category (string-ascii 50)))
    (let
        ((resource-id (+ (var-get resource-counter) u1)))
        (asserts! (> (len title) u0) err-invalid-input)
        (map-set bereavement-resources resource-id {
            title: title,
            resource-type: resource-type,
            content-url: content-url,
            description: description,
            category: category,
            contributed-by: tx-sender,
            helpful-count: u0,
            verified: false,
            created-at: stacks-block-height
        })
        (var-set resource-counter resource-id)
        (ok resource-id)
    )
)

(define-public (mark-resource-helpful (resource-id uint))
    (let
        ((resource (unwrap! (map-get? bereavement-resources resource-id) err-not-found))
         (already-marked (default-to false (map-get? resource-helpful { resource-id: resource-id, user: tx-sender }))))
        (asserts! (not already-marked) err-already-exists)
        (map-set resource-helpful { resource-id: resource-id, user: tx-sender } true)
        (map-set bereavement-resources resource-id 
            (merge resource { helpful-count: (+ (get helpful-count resource) u1) }))
        (ok true)
    )
)

(define-public (verify-resource (resource-id uint))
    (let
        ((resource (unwrap! (map-get? bereavement-resources resource-id) err-not-found)))
        (asserts! (is-verifier tx-sender) err-unauthorized)
        (map-set bereavement-resources resource-id 
            (merge resource { verified: true }))
        (ok true)
    )
)

;; Memorial Services
(define-public (create-memorial-service
    (title (string-ascii 200))
    (service-date uint)
    (location (string-ascii 100))
    (description (string-utf8 500))
    (privacy-level (string-ascii 20)))
    (let
        ((memorial-id (+ (var-get memorial-counter) u1)))
        (asserts! (> (len title) u0) err-invalid-input)
        (map-set memorial-services memorial-id {
            title: title,
            organizer: tx-sender,
            service-date: service-date,
            location: location,
            description: description,
            privacy-level: privacy-level,
            attendee-count: u0,
            status: "planned",
            created-at: stacks-block-height
        })
        (var-set memorial-counter memorial-id)
        (ok memorial-id)
    )
)

(define-public (update-memorial-status 
    (memorial-id uint) 
    (new-status (string-ascii 20)))
    (let
        ((memorial (unwrap! (map-get? memorial-services memorial-id) err-not-found)))
        (asserts! (is-eq (get organizer memorial) tx-sender) err-unauthorized)
        (map-set memorial-services memorial-id 
            (merge memorial { status: new-status }))
        (ok true)
    )
)

;; Progress Tracking
(define-public (record-milestone)
    (let
        ((progress (get-user-progress tx-sender)))
        (map-set grief-progress tx-sender 
            (merge progress { 
                milestones-achieved: (+ (get milestones-achieved progress) u1),
                last-check-in: stacks-block-height
            }))
        (ok true)
    )
)

(define-public (update-support-level (level (string-ascii 20)))
    (let
        ((progress (get-user-progress tx-sender)))
        (map-set grief-progress tx-sender 
            (merge progress { 
                support-level: level,
                last-check-in: stacks-block-height,
                check-ins-completed: (+ (get check-ins-completed progress) u1)
            }))
        (ok true)
    )
)

;; Family Support
(define-public (connect-family-support 
    (supported principal)
    (relationship (string-ascii 50)))
    (begin
        (asserts! (> (len relationship) u0) err-invalid-input)
        (map-set family-support 
            { supporter: tx-sender, supported: supported }
            {
                relationship: relationship,
                connected-at: stacks-block-height,
                active: true
            })
        (ok true)
    )
)

;; Admin Functions
(define-public (add-verifier (verifier principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set verifiers verifier true)
        (ok true)
    )
)

(define-public (remove-verifier (verifier principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set verifiers verifier false)
        (ok true)
    )
)

;; Read-Only Functions
(define-read-only (get-counselor (counselor-id uint))
    (map-get? grief-counselors counselor-id)
)

(define-read-only (get-counselor-by-principal (counselor principal))
    (match (map-get? principal-to-counselor counselor)
        counselor-id (map-get? grief-counselors counselor-id)
        none
    )
)

(define-read-only (get-session (session-id uint))
    (map-get? client-sessions session-id)
)

(define-read-only (get-support-group (group-id uint))
    (map-get? support-groups group-id)
)

(define-read-only (get-group-membership (group-id uint) (member principal))
    (map-get? group-memberships { group-id: group-id, member: member })
)

(define-read-only (get-resource (resource-id uint))
    (map-get? bereavement-resources resource-id)
)

(define-read-only (get-memorial-service (memorial-id uint))
    (map-get? memorial-services memorial-id)
)

(define-read-only (get-user-progress (user principal))
    (default-to 
        { 
            milestones-achieved: u0, 
            check-ins-completed: u0, 
            sessions-attended: u0,
            groups-joined: u0,
            last-check-in: u0,
            support-level: "seeking"
        }
        (map-get? grief-progress user))
)

(define-read-only (is-verifier (user principal))
    (default-to false (map-get? verifiers user))
)

(define-read-only (get-counselor-count)
    (var-get counselor-counter)
)

(define-read-only (get-group-count)
    (var-get group-counter)
)

(define-read-only (get-resource-count)
    (var-get resource-counter)
)

(define-read-only (get-memorial-count)
    (var-get memorial-counter)
)

(define-read-only (get-session-count)
    (var-get session-counter)
)

;; Private Helper Functions
(define-private (update-client-progress (client principal))
    (let
        ((progress (get-user-progress client)))
        (map-set grief-progress client 
            (merge progress { 
                sessions-attended: (+ (get sessions-attended progress) u1),
                last-check-in: stacks-block-height
            }))
    )
)

(define-private (update-group-joined (member principal))
    (let
        ((progress (get-user-progress member)))
        (map-set grief-progress member 
            (merge progress { 
                groups-joined: (+ (get groups-joined progress) u1),
                last-check-in: stacks-block-height
            }))
    )
)

;; Initialize contract owner as verifier
(map-set verifiers contract-owner true)
