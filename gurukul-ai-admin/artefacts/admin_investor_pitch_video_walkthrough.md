# Gurukul.AI Admin Control Center — 3-Minute Investor & Pre-Sales Pitch Video

> [!IMPORTANT]
> **Deliverable Summary**
> - **Video File (Artifact):** [Gurukul_AI_Admin_Investor_Pitch_Video.mp4](file:///../demo-videos/Gurukul_AI_Admin_Investor_Pitch_Video.mp4)
> - **Video File (Workspace Root):** [Gurukul_AI_Admin_Investor_Pitch_Video.mp4](file:///C:/Users/amits/Workspace/Gurukul.AI/Gurukul_AI_Admin_Investor_Pitch_Video.mp4)
> - **Video File (Admin Portal Repo):** [Gurukul_AI_Admin_Investor_Pitch_Video.mp4](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/Gurukul_AI_Admin_Investor_Pitch_Video.mp4)
> - **Format & Compression:** `1920x1080` Full HD • H.264 MP4 (`180.0s` / `3:00` exact duration • `1,800` frames at `10 fps`)
> - **Zero-CRUD Compliance:** 100% read-only walkthrough across both **`SUPER-ADMIN`** (`super.admin@gmail.com`) and **`ADMIN` / `SYS-ADMIN`** (`admin@gmail.com`) user journeys—every form and modal is opened, explained with glowing callouts and animated pointers, and closed via **Cancel** or **`X`**.

---

## Embedded 3-Minute Investor Pitch Video

![Gurukul.AI Admin Control Center — 3-Minute Investor & Pre-Sales Pitch Video](../demo-videos/Gurukul_AI_Admin_Investor_Pitch_Video.mp4)

---

## Architecture & Supporting Microservices Covered

```mermaid
flowchart LR
    UI["Gurukul.AI Admin Control Center\n(http://127.0.0.1/admin/)"]
    IAM["User IAM & RBAC Service (:8082)\n/user-iam-rbac-mgmt-rest/v1"]
    PROF["User Profile Service (:8083)\n/user-profile-mgmt-rest/v1"]
    CFG["Config Props Service (:8085)\n/config-props-mgmt-rest/v1"]

    UI -->|Auth, Admin Signup, Role Change,\nForce Logout, Role Privileges, IAM Audit| IAM
    UI -->|Extended Profiles, Avatar Fallback,\nKYC & Active Flags, Profile Audit| PROF
    UI -->|Property Groups, Lookup Items,\nConfig Audit Trail, 6h Cache + ETag| CFG
    IAM -.->|DDD Role Sync| PROF
```

- **Frontend Portal:** [gurukul-ai-admin-web-portal-ui](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/README.md) ([App.tsx](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/src/App.tsx))
- **Backend Service 1 — IAM & RBAC (`:8082`):** [gurukul-ai-user-iam-and-rbac-mgmt-service](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-user-iam-and-rbac-mgmt-service/README.md)
- **Backend Service 2 — User Profile Management (`:8083`):** [gurukul-ai-user-profile-mgmt-service](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-user-profile-mgmt-service/README.md)
- **Backend Service 3 — Config Properties Management (`:8085`):** [gurukul-ai-config-props-mgmt-service](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-config-props-mgmt-service/README.md)

---

## Two-Section Storyboard & Timestamp Index (`0:00 – 3:00`)

| Timestamp | Section | Module / Screen | Key Investor & Pre-Sales Takeaway |
| :--- | :--- | :--- | :--- |
| **`0:00 – 0:15`** | **Opening Summary** | Executive Architecture & Two-Section Overview | Introduces the 3-microservice backbone (`:8082` IAM, `:8083` Profile, `:8085` Config Props) and the hierarchical distinction between `SUPER-ADMIN` and `ADMIN` / `SYS-ADMIN`. |
| **`0:15 – 0:23`** | **Section 1 (`SUPER-ADMIN`)** | Sign-In as `super.admin@gmail.com` | Authenticates the single ecosystem `SUPER-ADMIN` account via `AuthModal`. |
| **`0:23 – 0:31`** | **Section 1 (`SUPER-ADMIN`)** | Administrative Access ➔ `My Profile` (`/my-profile`) | Highlights the `SUPER-ADMIN` header badge, Dark/Light theme switcher, cascading avatar resolution (`:8083` ➔ `:8082` fallback), and `Admin Signup` unlocked in the sidebar. |
| **`0:31 – 0:42`** | **Section 1 (`SUPER-ADMIN`)** | Administrative Access ➔ `Admin Signup` (`/admin-signup`) | **Exclusively visible to `SUPER-ADMIN`** ([AdminSignup.tsx](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/src/components/AdminSignup.tsx)) — provisions new `ADMIN`, `SYS-ADMIN`, and `BIZ-OPS` officers in an atomic 3-step flow. |
| **`0:42 – 0:52`** | **Section 1 (`SUPER-ADMIN`)** | User Identity & Roles ➔ `Role Change Console` (`/role-change`) | Demonstrates `SUPER-ADMIN` authority to assign/revoke elevated roles (`ADMIN`, `SYS-ADMIN`, `BIZ-OPS`) synced across IAM and Profile DBs via DDD ([AdminRoleChange.tsx](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/src/components/AdminRoleChange.tsx)). |
| **`0:52 – 1:00`** | **Section 1 (`SUPER-ADMIN`)** | User Identity & Roles ➔ `Force Logout Panel` (`/force-logout`) | Instant security containment: invalidates active sessions (`user_sessions`) and JWT tokens (`user_auth_tokens`). |
| **`1:00 – 1:16`** | **Section 1 (`SUPER-ADMIN`)** | Ecosystem Administration ➔ `User Profiles` & `Inspect Detail` Modal | Shows unrestricted directory inspection and full edit access across all accounts (including `SUPER-ADMIN`), then closes modal (`X`) and signs out. |
| **`1:16 – 1:33`** | **Section 2 (`ADMIN` / `SYS-ADMIN`)** | Sign-In as `admin@gmail.com` & Sidebar RBAC | Signs in as `ADMIN` and highlights that **`Admin Signup` is automatically omitted** from the `Administrative Access` sidebar section. |
| **`1:33 – 1:53`** | **Section 2 (`ADMIN` / `SYS-ADMIN`)** | Other User Profile Updates (`Fetch Profile`, `Update KYC`, `Update Active`) | Walks through targeted profile lookup by email, KYC verification flag (`isKYCDone`) toggling, and account suspension/reactivation (`isActive`). |
| **`1:53 – 2:04`** | **Section 2 (`ADMIN` / `SYS-ADMIN`)** | `User Profiles` ➔ `SUPER-ADMIN` Protection Guardrail | Clicking `Inspect Detail` on `super.admin@gmail.com` while logged in as `ADMIN` locks all editing fields and displays the security guardrail banner ([AdminUserProfiles.tsx](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/src/components/AdminUserProfiles.tsx)). |
| **`2:04 – 2:17`** | **Section 2 (`ADMIN` / `SYS-ADMIN`)** | `System Audit Logs` ➔ `IAM Logs` (`:8082`) & `Profile Logs` (`:8083`) | Unified paginated compliance log viewer switching between IAM authentication/role logs and Profile/KYC modification logs ([AdminAuditLogs.tsx](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/src/components/AdminAuditLogs.tsx)). |
| **`2:17 – 2:27`** | **Section 2 (`ADMIN` / `SYS-ADMIN`)** | Privileges Configuration ➔ `Role Privileges` (`/role-privileges`) | Two-column RBAC matrix mapping `Default` (`Read`, `Write`, `Update`, `Delete`) and custom category permissions to target roles ([AdminRolePrivileges.tsx](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/src/components/AdminRolePrivileges.tsx)). |
| **`2:27 – 2:54`** | **Section 2 (`ADMIN` / `SYS-ADMIN`)** | System Configurations ➔ `Config Properties` (`/config-properties`) | Showcases `Property Groups` accordion drill-down, `+ New Config Group` modal (closed via **Cancel**), `Audit Trail` with expanded JSON payload, and `Cache TTL Settings` (`21,600s` / 6-hour HTTP `Cache-Control` + MD5 `ETag` `304 Not Modified`) ([AdminConfigProperties.tsx](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-admin-web-portal-ui/src/components/AdminConfigProperties.tsx)). |
| **`2:54 – 3:00`** | **Closing Summary** | Executive Investor Summary | Recaps defense-in-depth RBAC, cross-service DDD synchronization, and zero-downtime configuration governance. |

---

## Full-View (`1920x1080`) Portal Captures Gallery

````carousel
![01 — Section 1: SUPER-ADMIN Sign-In (super.admin@gmail.com)](./screenshots/admin_01_superadmin_login.png)
<!-- slide -->
![02 — Section 1: SUPER-ADMIN My Profile & Header Badge (Admin Signup Visible in Sidebar)](./screenshots/admin_02_superadmin_my_profile.png)
<!-- slide -->
![03 — Section 1: Exclusive Admin Signup Module (ADMIN, SYS-ADMIN, BIZ-OPS Provisioning)](./screenshots/admin_03_superadmin_signup.png)
<!-- slide -->
![04 — Section 1: Role Change Console (Unrestricted Elevated Role Assignment)](./screenshots/admin_04_superadmin_role_change.png)
<!-- slide -->
![05 — Section 1: Force Logout Panel (Session & JWT Revocation)](./screenshots/admin_05_superadmin_force_logout.png)
<!-- slide -->
![06 — Section 1: User Profiles Explorer as SUPER-ADMIN](./screenshots/admin_06_superadmin_user_profiles.png)
<!-- slide -->
![07 — Section 1: Unrestricted Inspect Detail Modal as SUPER-ADMIN](./screenshots/admin_07_superadmin_inspect_modal.png)
<!-- slide -->
![08 — Section 2: ADMIN / SYS-ADMIN Sign-In (admin@gmail.com)](./screenshots/admin_08_admin_login.png)
<!-- slide -->
![09 — Section 2: ADMIN Landing View (Admin Signup Hidden by RBAC)](./screenshots/admin_09_admin_my_profile_sidebar.png)
<!-- slide -->
![10 — Section 2: Fetch User Profile Lookup](./screenshots/admin_10_admin_fetch_profile.png)
<!-- slide -->
![11 — Section 2: Update KYC Verification Flag](./screenshots/admin_11_admin_update_kyc.png)
<!-- slide -->
![12 — Section 2: Update Account Active Status](./screenshots/admin_12_admin_update_active.png)
<!-- slide -->
![13 — Section 2: User Profiles SUPER-ADMIN Protection Guardrail Banner](./screenshots/admin_13_admin_superadmin_guardrail.png)
<!-- slide -->
![14 — Section 2: System Audit Logs — IAM Logs (:8082)](./screenshots/admin_14_admin_audit_iam_logs.png)
<!-- slide -->
![15 — Section 2: System Audit Logs — Profile Logs (:8083)](./screenshots/admin_15_admin_audit_profile_logs.png)
<!-- slide -->
![16 — Section 2: Role Privileges Two-Column Matrix](./screenshots/admin_16_admin_role_privileges.png)
<!-- slide -->
![17 — Section 2: Config Properties — Property Groups Accordion](./screenshots/admin_17_admin_config_groups.png)
<!-- slide -->
![18 — Section 2: Create Configuration Property Group Modal (Zero-CRUD Cancel)](./screenshots/admin_18_admin_new_group_modal.png)
<!-- slide -->
![19 — Section 2: Config Properties — Audit Trail & Expanded JSON Payload](./screenshots/admin_19_admin_config_audit_trail.png)
<!-- slide -->
![20 — Section 2: Config Properties — Cache TTL Settings (6h HTTP Cache + ETag)](./screenshots/admin_20_admin_config_cache_ttl.png)
````
