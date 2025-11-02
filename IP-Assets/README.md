# Blockchain IP Registry

A decentralized intellectual property registration system built on the Stacks blockchain. This smart contract enables creators to establish immutable, timestamped ownership records of intellectual property through cryptographic hashing.

## Overview

The Blockchain IP Registry provides a transparent and immutable system for registering, transferring, and managing intellectual property rights on the blockchain. Each IP asset is identified by a unique content hash and asset ID, creating an unforgeable proof of creation timestamp.

## Key Features

### Core Functionality

- **IP Asset Registration**: Register intellectual property with cryptographic proof of creation
- **Ownership Transfer**: Transfer IP ownership rights to other principals
- **Hash Verification**: Verify content authenticity using cryptographic hashes
- **Metadata Management**: Update and maintain asset metadata URIs
- **License Management**: Grant and revoke usage licenses for registered IP
- **Batch Registration**: Register multiple IP assets in a single transaction
- **Status Control**: Activate or deactivate IP registrations

### Security Features

- Access control with owner and administrator privileges
- Duplicate hash prevention
- Invalid principal address validation
- Registration fee management with configurable limits
- License expiration and revocation mechanisms

## Contract Architecture

### Data Structures

**IP Assets Map**
```
{ asset-id: uint } => {
  creator: principal,
  owner: principal,
  registered-at: uint,
  content-hash: (buff 32),
  metadata-uri: (string-utf8 256),
  is-active: bool
}
```

**Hash Registry Map**
```
{ content-hash: (buff 32) } => { asset-id: uint }
```

**IP Licenses Map**
```
{ asset-id: uint, licensee: principal } => {
  license-type: (string-utf8 64),
  granted-at: uint,
  expires-at: (optional uint),
  terms: (string-utf8 256),
  is-revoked: bool
}
```

### State Variables

- `contract-admin`: Principal with elevated contract management privileges
- `next-asset-id`: Sequential counter for unique asset identification
- `registration-fee`: Cost in microSTX for registering new IP assets
- `total-licenses-issued`: Counter for total licenses granted
- `max-fee-limit`: Maximum allowable registration fee (1,000,000,000 microSTX)

## Public Functions

### Administrative Functions

**transfer-admin-rights**
```clarity
(transfer-admin-rights (new-admin principal))
```
Transfers contract administration rights to a new principal. Requires admin privileges.

**set-registration-fee**
```clarity
(set-registration-fee (new-fee uint))
```
Updates the registration fee for new IP assets. Requires admin privileges and fee must not exceed maximum limit.

### IP Registration

**register-ip-asset**
```clarity
(register-ip-asset (hash (buff 32)) (metadata (string-utf8 256)))
```
Registers a new IP asset with a 32-byte content hash and metadata URI. Returns the new asset ID.

Requirements:
- Hash must be exactly 32 bytes
- Hash cannot be zero value
- Hash must not already exist in registry
- Metadata cannot be empty
- Registration fee payment (if applicable)

**register-batch**
```clarity
(register-batch 
  (hash-1 (buff 32)) (metadata-1 (string-utf8 256))
  (hash-2 (optional (buff 32))) (metadata-2 (optional (string-utf8 256)))
  (hash-3 (optional (buff 32))) (metadata-3 (optional (string-utf8 256))))
```
Registers up to three IP assets in a single transaction for gas efficiency.

### Ownership Management

**transfer-ownership**
```clarity
(transfer-ownership (asset-id uint) (recipient principal))
```
Transfers IP asset ownership to a specified recipient. Only the current owner can initiate transfer.

**update-metadata**
```clarity
(update-metadata (asset-id uint) (new-metadata (string-utf8 256)))
```
Updates the metadata URI for an existing IP asset. Only the owner can update metadata.

**set-active-status**
```clarity
(set-active-status (asset-id uint) (active bool))
```
Activates or deactivates an IP asset registration. Can be called by owner or admin.

### License Management

**grant-license**
```clarity
(grant-license 
  (asset-id uint)
  (licensee principal)
  (license-type (string-utf8 64))
  (expiration (optional uint))
  (terms (string-utf8 256)))
```
Grants a usage license for an IP asset to a specified principal. Only the owner can grant licenses.

Requirements:
- Valid asset ID and licensee principal
- License type and terms cannot be empty
- Expiration (if provided) must be in the future
- No existing valid license for the same licensee

**revoke-license**
```clarity
(revoke-license (asset-id uint) (licensee principal))
```
Revokes an existing license for an IP asset. Can be called by owner or admin.

## Read-Only Functions

### Asset Queries

- `get-asset-details (asset-id uint)`: Returns complete asset record
- `get-owner (asset-id uint)`: Returns current owner principal
- `get-creator (asset-id uint)`: Returns original creator principal
- `is-active (asset-id uint)`: Returns active status
- `get-total-assets ()`: Returns total number of registered assets

### Hash Verification

- `verify-hash (asset-id uint) (hash (buff 32))`: Verifies if hash matches registered content
- `is-hash-registered (hash (buff 32))`: Checks if hash exists in registry
- `get-asset-by-hash (hash (buff 32))`: Retrieves asset ID for a given hash

### License Queries

- `get-license-details (asset-id uint) (licensee principal)`: Returns license information
- `has-valid-license (asset-id uint) (licensee principal)`: Checks if licensee has valid active license
- `get-total-licenses ()`: Returns total number of licenses issued

### Configuration

- `get-registration-fee ()`: Returns current registration fee in microSTX
- `get-admin ()`: Returns current contract administrator address

## Events

The contract emits the following events for off-chain tracking:

- `ip-registered`: Emitted when new IP asset is registered
- `ownership-transferred`: Emitted when ownership changes
- `metadata-updated`: Emitted when metadata is updated
- `status-changed`: Emitted when active status changes
- `license-granted`: Emitted when new license is granted
- `license-revoked`: Emitted when license is revoked

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u1000 | ERR-UNAUTHORIZED-ACCESS | Caller lacks required permissions |
| u1001 | ERR-INVALID-HASH-LENGTH | Hash is not 32 bytes |
| u1002 | ERR-EMPTY-HASH-VALUE | Hash cannot be zero value |
| u1003 | ERR-DUPLICATE-HASH-ENTRY | Hash already registered |
| u1004 | ERR-RECORD-NOT-FOUND | Asset ID does not exist |
| u1005 | ERR-INVALID-ASSET-ID | Invalid asset ID format |
| u1006 | ERR-ASSET-ID-OUT-OF-RANGE | Asset ID exceeds valid range |
| u1007 | ERR-NOT-ADMIN | Requires admin privileges |
| u1008 | ERR-REVOKED-REGISTRATION | Asset is not active |
| u1009 | ERR-ARRAY-SIZE-MISMATCH | Array size validation failed |
| u1010 | ERR-BATCH-SIZE-EXCEEDED | Batch size limit exceeded |
| u1011 | ERR-REGISTRATION-FAILED | Registration process failed |
| u1012 | ERR-INVALID-ADDRESS | Invalid principal address |
| u1013 | ERR-INVALID-FEE-AMOUNT | Invalid fee amount |
| u1014 | ERR-EMPTY-METADATA | Metadata cannot be empty |
| u1015 | ERR-FEE-LIMIT-EXCEEDED | Fee exceeds maximum limit |
| u1016 | ERR-LICENSE-NOT-FOUND | License does not exist |
| u1017 | ERR-LICENSE-EXPIRED | License has expired |
| u1018 | ERR-LICENSE-ALREADY-EXISTS | Valid license already exists |

## Usage Examples

### Registering an IP Asset

```clarity
(contract-call? .ip-registry register-ip-asset
  0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef
  u"ipfs://QmXxXxXxXxXxXxXxXxXxXxXxXxXxXxXxXxXxXxXxXxXx")
```

### Transferring Ownership

```clarity
(contract-call? .ip-registry transfer-ownership
  u1
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Granting a License

```clarity
(contract-call? .ip-registry grant-license
  u1
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
  u"commercial-use"
  (some u52560)  ;; expires at block height 52560
  u"License for commercial usage with attribution")
```

### Verifying Content Hash

```clarity
(contract-call? .ip-registry verify-hash
  u1
  0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef)
```

## Security Considerations

1. **Hash Uniqueness**: Each content hash can only be registered once, preventing duplicate claims
2. **Ownership Verification**: All ownership-dependent operations verify caller identity
3. **Active Status**: Revoked/inactive assets cannot be modified or licensed
4. **License Validation**: License expiration and revocation status are checked before use
5. **Fee Limits**: Registration fees have a hard cap to prevent excessive charges
6. **Principal Validation**: Zero address cannot be used for ownership or licensing