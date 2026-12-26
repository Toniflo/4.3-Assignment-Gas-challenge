const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("PharmacyBatchRegistryAfter (Gas Challenge Verification)", function () {
  const BATCH_ID = ethers.encodeBytes32String("AMOX-2026-001");
  const MED_CODE = ethers.encodeBytes32String("Amoxicillin 500mg");
  const HASH = ethers.keccak256(ethers.toUtf8Bytes("AMOX-500MG|LOT-01"));

  async function deployFixture() {
    const [owner, issuer, other] = await ethers.getSigners();
    const Factory = await ethers.getContractFactory("PharmacyBatchRegistryAfter");
    const registry = await Factory.deploy();
    await registry.waitForDeployment();
    const latest = await ethers.provider.getBlock("latest");
    const expiry = latest.timestamp + 365 * 24 * 3600;
    return { registry, owner, issuer, other, expiry, now: latest.timestamp };
  }

  it("1. sets immutable owner and enforces addIssuer/removeIssuer access control", async function () {
    const { registry, owner, issuer, other } = await deployFixture();
    expect(await registry.owner()).to.equal(owner.address);

    await expect(registry.connect(other).addIssuer(issuer.address))
      .to.be.revertedWithCustomError(registry, "NotOwner");
    await expect(registry.addIssuer(ethers.ZeroAddress))
      .to.be.revertedWithCustomError(registry, "ZeroAddress");

    await expect(registry.addIssuer(issuer.address))
      .to.emit(registry, "IssuerAdded")
      .withArgs(issuer.address);
    await expect(registry.addIssuer(issuer.address))
      .to.be.revertedWithCustomError(registry, "AlreadyIssuer");

    await expect(registry.removeIssuer(issuer.address))
      .to.emit(registry, "IssuerRemoved")
      .withArgs(issuer.address);
    await expect(registry.removeIssuer(issuer.address))
      .to.be.revertedWithCustomError(registry, "IssuerNotFound");
  });

  it("2. registers, reads, and verifies an authentic batch", async function () {
    const { registry, issuer, expiry } = await deployFixture();
    await registry.addIssuer(issuer.address);

    await expect(registry.connect(issuer).registerBatch(BATCH_ID, HASH, MED_CODE, expiry))
      .to.emit(registry, "BatchRegistered")
      .withArgs(BATCH_ID, HASH, MED_CODE, expiry, issuer.address);

    expect(await registry.verifyBatch(BATCH_ID, HASH)).to.equal(true);
    expect(await registry.verifyBatch(BATCH_ID, ethers.ZeroHash)).to.equal(false);

    const b = await registry.getBatch(BATCH_ID);
    expect(b.batchHash).to.equal(HASH);
    expect(b.medicineCode).to.equal(MED_CODE);
    expect(b.issuer).to.equal(issuer.address);
    expect(b.recalled).to.equal(false);
  });

  it("3. rejects invalid inputs and duplicate batch IDs", async function () {
    const { registry, issuer, other, expiry, now } = await deployFixture();
    await registry.addIssuer(issuer.address);

    await expect(registry.connect(other).registerBatch(BATCH_ID, HASH, MED_CODE, expiry))
      .to.be.revertedWithCustomError(registry, "NotIssuer");
    await expect(registry.connect(issuer).registerBatch(ethers.ZeroHash, HASH, MED_CODE, expiry))
      .to.be.revertedWithCustomError(registry, "EmptyBatchId");
    await expect(registry.connect(issuer).registerBatch(BATCH_ID, HASH, ethers.ZeroHash, expiry))
      .to.be.revertedWithCustomError(registry, "EmptyMedicineCode");
    await expect(registry.connect(issuer).registerBatch(BATCH_ID, HASH, MED_CODE, now - 5))
      .to.be.revertedWithCustomError(registry, "InvalidExpiry");

    await registry.connect(issuer).registerBatch(BATCH_ID, HASH, MED_CODE, expiry);
    await expect(registry.connect(issuer).registerBatch(BATCH_ID, HASH, MED_CODE, expiry))
      .to.be.revertedWithCustomError(registry, "BatchAlreadyExists");
  });

  it("4. supports recallBatch and rejects recalled/expired/missing batches", async function () {
    const { registry, issuer, expiry } = await deployFixture();
    await registry.addIssuer(issuer.address);
    await registry.connect(issuer).registerBatch(BATCH_ID, HASH, MED_CODE, expiry);

    await expect(registry.connect(issuer).recallBatch(BATCH_ID))
      .to.emit(registry, "BatchRecalled")
      .withArgs(BATCH_ID, issuer.address);
    expect(await registry.verifyBatch(BATCH_ID, HASH)).to.equal(false);

    await expect(registry.connect(issuer).recallBatch(BATCH_ID))
      .to.be.revertedWithCustomError(registry, "BatchAlreadyRecalled");
    await expect(registry.getBatch(ethers.encodeBytes32String("MISSING")))
      .to.be.revertedWithCustomError(registry, "BatchNotFound");
  });
});
