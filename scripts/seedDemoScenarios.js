const fs = require("fs");
const path = require("path");

async function main() {
  const contracts = await loadContracts();
  const signers = await ethers.getSigners();

  const classMembers = signers.slice(1, 11);
  const communityMembers = signers.slice(11, 17);
  const allMembers = [...classMembers, ...communityMembers].map((signer) => signer.address);

  console.log("Registering demo members...");
  const addMembersTx = await contracts.memberRegistry.addMembers(allMembers);
  await addMembersTx.wait();

  console.log("Creating scenario 1 root context...");
  const classTx = await contracts.contextGovernance.createRootContext(
    "班级班长选举（第一层）",
    "全班先自由组队，每组选出代表，再进入下一轮选举。",
    0,
    1,
    classMembers.map((signer) => signer.address)
  );
  await classTx.wait();

  console.log("Creating scenario 2 root context...");
  const communityTx = await contracts.contextGovernance.createRootContext(
    "社区家庭代表选举（第一层）",
    "家庭先形成小组，每组选出家庭代表，再进入社区提案表决层。",
    0,
    1,
    communityMembers.map((signer) => signer.address)
  );
  await communityTx.wait();

  console.log("");
  console.log("Demo scenarios are ready.");
  console.log("Scenario 1 context id: 1");
  console.log("Scenario 2 context id: 2");
  console.log("You can now use the frontend to complete grouping, elections, and proposal voting.");
}

async function loadContracts() {
  const deployedPath = path.join(__dirname, "..", "frontend", "src", "contracts", "deployed.json");
  const deployed = JSON.parse(fs.readFileSync(deployedPath, "utf8"));

  return {
    memberRegistry: await ethers.getContractAt("MemberRegistry", deployed.memberRegistry),
    governedBox: await ethers.getContractAt("GovernedBox", deployed.governedBox),
    contextGovernance: await ethers.getContractAt("ContextGovernance", deployed.contextGovernance)
  };
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
