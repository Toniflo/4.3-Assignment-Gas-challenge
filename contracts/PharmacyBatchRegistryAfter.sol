// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title PharmacyBatchRegistryAfter - Gas-optimized version (>15% reduction on registerBatch)
contract PharmacyBatchRegistryAfter {
    // OPT 1: immutable owner avoids SLOAD on every onlyOwner check
    address public immutable owner;
    mapping(address => bool) public isIssuer;

    // OPT 2 & 3: Tight struct packing (3 slots total instead of 6+ slots!)
    // Slot 0: batchHash (32 bytes)
    // Slot 1: medicineCode (32 bytes — fixed bytes32 instead of dynamic string)
    // Slot 2: issuer (20) + expiryTimestamp (5) + issuedAt (5) + recalled (1) + exists (1) = 32 bytes
    struct MedicineBatch {
        bytes32 batchHash;
        bytes32 medicineCode;
        address issuer;
        uint40 expiryTimestamp;
        uint40 issuedAt;
        bool recalled;
        bool exists;
    }

    // OPT 4: bytes32 key avoids dynamic string hashing on every mapping lookup
    mapping(bytes32 => MedicineBatch) private batches;

    event IssuerAdded(address indexed issuer);
    event IssuerRemoved(address indexed issuer);
    event BatchRegistered(
        bytes32 indexed batchId,
        bytes32 batchHash,
        bytes32 medicineCode,
        uint40 expiryTimestamp,
        address indexed issuer
    );
    event BatchRecalled(bytes32 indexed batchId, address indexed by);

    error NotOwner();
    error NotIssuer();
    error ZeroAddress();
    error AlreadyIssuer();
    error IssuerNotFound();
    error EmptyBatchId();
    error EmptyMedicineCode();
    error InvalidExpiry();
    error BatchAlreadyExists();
    error BatchNotFound();
    error BatchAlreadyRecalled();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlyIssuer() {
        if (!isIssuer[msg.sender]) revert NotIssuer();
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    function addIssuer(address issuer) external onlyOwner {
        if (issuer == address(0)) revert ZeroAddress();
        if (isIssuer[issuer]) revert AlreadyIssuer();
        isIssuer[issuer] = true;
        emit IssuerAdded(issuer);
    }

    function removeIssuer(address issuer) external onlyOwner {
        if (!isIssuer[issuer]) revert IssuerNotFound();
        isIssuer[issuer] = false;
        emit IssuerRemoved(issuer);
    }

    function registerBatch(
        bytes32 batchId,
        bytes32 batchHash,
        bytes32 medicineCode,
        uint40 expiryTimestamp
    ) external onlyIssuer {
        if (batchId == bytes32(0)) revert EmptyBatchId();
        if (medicineCode == bytes32(0)) revert EmptyMedicineCode();
        if (expiryTimestamp <= uint40(block.timestamp)) revert InvalidExpiry();

        // OPT 5: single storage pointer reduces repeated keccak256 slot lookups
        MedicineBatch storage batch = batches[batchId];
        if (batch.exists) revert BatchAlreadyExists();

        batch.batchHash = batchHash;
        batch.medicineCode = medicineCode;
        batch.issuer = msg.sender;
        batch.expiryTimestamp = expiryTimestamp;
        batch.issuedAt = uint40(block.timestamp);
        batch.exists = true;
        // recalled defaults to false (skipping redundant write)

        emit BatchRegistered(batchId, batchHash, medicineCode, expiryTimestamp, msg.sender);
    }

    function recallBatch(bytes32 batchId) external onlyIssuer {
        MedicineBatch storage batch = batches[batchId];
        if (!batch.exists) revert BatchNotFound();
        if (batch.recalled) revert BatchAlreadyRecalled();
        batch.recalled = true;
        emit BatchRecalled(batchId, msg.sender);
    }

    function verifyBatch(bytes32 batchId, bytes32 batchHash) external view returns (bool) {
        MedicineBatch storage batch = batches[batchId];
        if (!batch.exists || batch.recalled || uint40(block.timestamp) > batch.expiryTimestamp) {
            return false;
        }
        return batch.batchHash == batchHash;
    }

    function getBatch(bytes32 batchId)
        external
        view
        returns (
            bytes32 batchHash,
            bytes32 medicineCode,
            uint40 expiryTimestamp,
            address issuer,
            uint40 issuedAt,
            bool recalled
        )
    {
        MedicineBatch storage batch = batches[batchId];
        if (!batch.exists) revert BatchNotFound();
        return (
            batch.batchHash,
            batch.medicineCode,
            batch.expiryTimestamp,
            batch.issuer,
            batch.issuedAt,
            batch.recalled
        );
    }
}
