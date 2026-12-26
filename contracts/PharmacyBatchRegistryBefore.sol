// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title PharmacyBatchRegistryBefore - Baseline unoptimized contract (Assignment 2.5)
contract PharmacyBatchRegistryBefore {
    address public owner;
    mapping(address => bool) public isIssuer;

    struct MedicineBatch {
        bytes32 batchHash;       // slot 0
        string medicineName;     // slot 1 (+ dynamic slot)
        uint256 expiryTimestamp; // slot 2
        address issuer;          // slot 3
        uint256 issuedAt;        // slot 4
        bool recalled;           // slot 5 (packed with exists)
        bool exists;
    }

    mapping(string => MedicineBatch) private batches;

    event IssuerAdded(address indexed issuer);
    event IssuerRemoved(address indexed issuer);
    event BatchRegistered(
        string indexed batchId,
        bytes32 batchHash,
        string medicineName,
        uint256 expiryTimestamp,
        address indexed issuer
    );
    event BatchRecalled(string indexed batchId, address indexed by);

    error NotOwner();
    error NotIssuer();
    error ZeroAddress();
    error AlreadyIssuer();
    error IssuerNotFound();
    error EmptyBatchId();
    error EmptyMedicineName();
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
        string calldata batchId,
        bytes32 batchHash,
        string calldata medicineName,
        uint256 expiryTimestamp
    ) external onlyIssuer {
        if (bytes(batchId).length == 0) revert EmptyBatchId();
        if (bytes(medicineName).length == 0) revert EmptyMedicineName();
        if (expiryTimestamp <= block.timestamp) revert InvalidExpiry();
        if (batches[batchId].exists) revert BatchAlreadyExists();

        batches[batchId] = MedicineBatch({
            batchHash: batchHash,
            medicineName: medicineName,
            expiryTimestamp: expiryTimestamp,
            issuer: msg.sender,
            issuedAt: block.timestamp,
            recalled: false,
            exists: true
        });

        emit BatchRegistered(batchId, batchHash, medicineName, expiryTimestamp, msg.sender);
    }

    function recallBatch(string calldata batchId) external onlyIssuer {
        MedicineBatch storage batch = batches[batchId];
        if (!batch.exists) revert BatchNotFound();
        if (batch.recalled) revert BatchAlreadyRecalled();
        batch.recalled = true;
        emit BatchRecalled(batchId, msg.sender);
    }

    function verifyBatch(string calldata batchId, bytes32 batchHash) external view returns (bool) {
        MedicineBatch storage batch = batches[batchId];
        if (!batch.exists || batch.recalled || block.timestamp > batch.expiryTimestamp) return false;
        return batch.batchHash == batchHash;
    }
}
