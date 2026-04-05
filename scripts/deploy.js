const fs = require("fs");
const path = require("path");

async function main() {
  const [deployer] = await ethers.getSigners();

  console.log("Deploying with account:", deployer.address);

  const MemberRegistry = await ethers.getContractFactory("MemberRegistry");
  const memberRegistry = await MemberRegistry.deploy(deployer.address);
  await memberRegistry.waitForDeployment();

  const GovernedBox = await ethers.getContractFactory("GovernedBox");
  const governedBox = await GovernedBox.deploy(
    deployer.address,
    "初始政策：尚未形成正式治理结果。"
  );
  await governedBox.waitForDeployment();

  const ContextGovernance = await ethers.getContractFactory("ContextGovernance");
  const contextGovernance = await ContextGovernance.deploy(
    await memberRegistry.getAddress(),
    await governedBox.getAddress(),
    deployer.address
  );
  await contextGovernance.waitForDeployment();

  const setGovernanceTx = await governedBox.setGovernance(await contextGovernance.getAddress());
  await setGovernanceTx.wait();

  console.log("MemberRegistry:", await memberRegistry.getAddress());
  console.log("GovernedBox:", await governedBox.getAddress());
  console.log("ContextGovernance:", await contextGovernance.getAddress());

  writeFrontendArtifacts({
    memberRegistry: await memberRegistry.getAddress(),
    governedBox: await governedBox.getAddress(),
    contextGovernance: await contextGovernance.getAddress()
  });
}

function writeFrontendArtifacts(addresses) {
  const frontendContractsDir = path.join(__dirname, "..", "frontend", "src", "contracts");
  const artifactsDir = path.join(__dirname, "..", "artifacts", "contracts");

  fs.mkdirSync(frontendContractsDir, { recursive: true });

  const networkInfo = {
    networkName: "localhost",
    chainId: 31337,
    ...addresses
  };

  fs.writeFileSync(
    path.join(frontendContractsDir, "deployed.json"),
    JSON.stringify(networkInfo, null, 2)
  );

  const contractFiles = [
    "MemberRegistry.sol/MemberRegistry.json",
    "GovernedBox.sol/GovernedBox.json",
    "ContextGovernance.sol/ContextGovernance.json"
  ];

  for (const relativePath of contractFiles) {
    const sourcePath = path.join(artifactsDir, relativePath);
    const targetName = path.basename(relativePath);
    fs.copyFileSync(sourcePath, path.join(frontendContractsDir, targetName));
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});

