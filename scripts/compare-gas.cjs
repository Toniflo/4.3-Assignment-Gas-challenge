const hre = require("hardhat");
const fs = require("node:fs");
const path = require("node:path");

async function main() {
  const [owner, issuer] = await hre.ethers.getSigners();
  const latest = await hre.ethers.provider.getBlock("latest");
  const expiry = latest.timestamp + 365 * 24 * 3600;
  const hash = hre.ethers.keccak256(hre.ethers.toUtf8Bytes("AMOX-500MG|LOT-2026-001"));

  const Before = await hre.ethers.getContractFactory("PharmacyBatchRegistryBefore");
  const before = await Before.deploy();
  await before.waitForDeployment();
  await (await before.connect(owner).addIssuer(issuer.address)).wait();

  const After = await hre.ethers.getContractFactory("PharmacyBatchRegistryAfter");
  const after = await After.deploy();
  await after.waitForDeployment();
  await (await after.connect(owner).addIssuer(issuer.address)).wait();

  const samples = [
    { idStr: "AMOX-2026-001", medStr: "Amoxicillin 500mg Capsules" },
    { idStr: "PARA-2026-002", medStr: "Paracetamol 500mg Tablets" },
    { idStr: "IBUP-2026-003", medStr: "Ibuprofen 400mg Coated" },
  ];

  const rows = [];
  for (const s of samples) {
    const rb = await (
      await before.connect(issuer).registerBatch(s.idStr, hash, s.medStr, expiry)
    ).wait();
    const ra = await (
      await after
        .connect(issuer)
        .registerBatch(
          hre.ethers.encodeBytes32String(s.idStr),
          hash,
          hre.ethers.encodeBytes32String(s.medStr),
          expiry
        )
    ).wait();
    const bGas = Number(rb.gasUsed);
    const aGas = Number(ra.gasUsed);
    const saved = bGas - aGas;
    const pct = ((saved / bGas) * 100).toFixed(2);
    rows.push({ label: s.idStr, beforeGas: bGas, afterGas: aGas, saved, pct: Number(pct) });
  }

  const avgBefore = Math.round(rows.reduce((s, r) => s + r.beforeGas, 0) / rows.length);
  const avgAfter = Math.round(rows.reduce((s, r) => s + r.afterGas, 0) / rows.length);
  const avgSaved = avgBefore - avgAfter;
  const avgPct = Number(((avgSaved / avgBefore) * 100).toFixed(2));

  const out = { rows, avgBefore, avgAfter, avgSaved, avgPct };
  fs.writeFileSync(path.join(__dirname, "..", "gas-compare.json"), JSON.stringify(out, null, 2), "utf8");
  console.log(JSON.stringify(out, null, 2));
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
