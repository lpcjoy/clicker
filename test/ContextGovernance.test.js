const { expect } = require("chai");
const { loadFixture } = require("@nomicfoundation/hardhat-toolbox/network-helpers");

describe("ContextGovernance", function () {
  async function deployFixture() {
    const [owner, alice, bob, carol, dave, erin, frank, outsider] = await ethers.getSigners();

    const MemberRegistry = await ethers.getContractFactory("MemberRegistry");
    const memberRegistry = await MemberRegistry.deploy(owner.address);
    await memberRegistry.waitForDeployment();

    const GovernedBox = await ethers.getContractFactory("GovernedBox");
    const governedBox = await GovernedBox.deploy(owner.address, "初始政策");
    await governedBox.waitForDeployment();

    const ContextGovernance = await ethers.getContractFactory("ContextGovernance");
    const contextGovernance = await ContextGovernance.deploy(
      await memberRegistry.getAddress(),
      await governedBox.getAddress(),
      owner.address
    );
    await contextGovernance.waitForDeployment();

    await governedBox.setGovernance(await contextGovernance.getAddress());

    await memberRegistry.addMembers([
      alice.address,
      bob.address,
      carol.address,
      dave.address,
      erin.address,
      frank.address
    ]);

    return {
      owner,
      alice,
      bob,
      carol,
      dave,
      erin,
      frank,
      outsider,
      memberRegistry,
      governedBox,
      contextGovernance
    };
  }

  async function buildElectionContext(fixture) {
    const { owner, alice, bob, carol, dave, erin, frank, contextGovernance } = fixture;

    await contextGovernance.connect(owner).createRootContext(
      "班级代表选举",
      "围绕班长事项的第一层自由组队与代表选举",
      0,
      1,
      [alice.address, bob.address, carol.address, dave.address, erin.address, frank.address]
    );

    await contextGovernance.connect(alice).createGroup(1, "第一组");
    await contextGovernance.connect(bob).joinGroup(1, 1);

    await contextGovernance.connect(carol).createGroup(1, "第二组");
    await contextGovernance.connect(dave).joinGroup(1, 2);

    await contextGovernance.connect(erin).createGroup(1, "第三组");
    await contextGovernance.connect(frank).joinGroup(1, 3);
  }

  it("registers members and creates contexts from registered participants", async function () {
    const { owner, alice, bob, outsider, memberRegistry, contextGovernance } = await loadFixture(deployFixture);

    expect(await memberRegistry.isMember(alice.address)).to.equal(true);
    expect(await memberRegistry.isMember(outsider.address)).to.equal(false);
    expect(await memberRegistry.memberCount()).to.equal(6n);

    await expect(
      contextGovernance.connect(owner).createRootContext(
        "非法事项",
        "包含未注册地址",
        0,
        1,
        [alice.address, outsider.address]
      )
    ).to.be.revertedWith("participant not registered");

    await contextGovernance.connect(owner).createRootContext(
      "班级事项",
      "只允许注册成员进入该事项",
      0,
      1,
      [alice.address, bob.address]
    );

    const contextInfo = await contextGovernance.getContext(1);
    expect(contextInfo.name).to.equal("班级事项");
    expect(contextInfo.participantCount).to.equal(2n);
    expect(await contextGovernance.isContextParticipant(1, alice.address)).to.equal(true);
    expect(await contextGovernance.isContextParticipant(1, outsider.address)).to.equal(false);
  });

  it("supports grouping and enforces one group per member per context", async function () {
    const fixture = await loadFixture(deployFixture);
    const { alice, bob, carol, outsider, contextGovernance } = fixture;

    await buildElectionContext(fixture);

    expect(await contextGovernance.getMemberGroupId(1, alice.address)).to.equal(1n);
    expect(await contextGovernance.getMemberGroupId(1, bob.address)).to.equal(1n);
    expect(await contextGovernance.getMemberGroupId(1, carol.address)).to.equal(2n);

    await expect(contextGovernance.connect(bob).joinGroup(1, 2)).to.be.revertedWith("already in group");
    await expect(contextGovernance.connect(alice).createGroup(1, "重复建组")).to.be.revertedWith("already in group");
    await expect(contextGovernance.connect(outsider).createGroup(1, "无资格组")).to.be.revertedWith(
      "not context participant"
    );
  });

  it("locks groups, elects representatives, and isolates identity by context", async function () {
    const fixture = await loadFixture(deployFixture);
    const { owner, alice, bob, carol, dave, erin, frank, contextGovernance } = fixture;

    await buildElectionContext(fixture);
    await contextGovernance.connect(owner).lockContextGroups(1);

    await expect(contextGovernance.connect(bob).joinGroup(1, 2)).to.be.revertedWith("grouping closed");

    await contextGovernance.connect(alice).voteGroupRepresentative(1, alice.address);
    await contextGovernance.connect(bob).voteGroupRepresentative(1, alice.address);
    await contextGovernance.connect(carol).voteGroupRepresentative(1, carol.address);
    await contextGovernance.connect(dave).voteGroupRepresentative(1, carol.address);
    await contextGovernance.connect(erin).voteGroupRepresentative(1, frank.address);
    await contextGovernance.connect(frank).voteGroupRepresentative(1, frank.address);

    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 1);
    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 2);
    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 3);

    expect(await contextGovernance.isRepresentative(1, alice.address)).to.equal(true);
    expect(await contextGovernance.isRepresentative(1, carol.address)).to.equal(true);
    expect(await contextGovernance.isRepresentative(1, frank.address)).to.equal(true);

    const rootContext = await contextGovernance.getContext(1);
    expect(rootContext.status).to.equal(3n);

    await contextGovernance.connect(owner).createChildContextFromRepresentatives(
      1,
      "班长候选层",
      "上一层代表进入下一层继续治理",
      1
    );

    expect(await contextGovernance.isContextParticipant(2, alice.address)).to.equal(true);
    expect(await contextGovernance.isContextParticipant(2, carol.address)).to.equal(true);
    expect(await contextGovernance.isContextParticipant(2, frank.address)).to.equal(true);
    expect(await contextGovernance.isContextParticipant(2, bob.address)).to.equal(false);

    const bobState = await contextGovernance.getAccountContextState(2, bob.address);
    expect(bobState.eligible).to.equal(false);
  });

  it("creates proposals, restricts voting to qualified participants, and executes governance results", async function () {
    const fixture = await loadFixture(deployFixture);
    const { owner, alice, bob, carol, dave, erin, frank, outsider, contextGovernance, governedBox } = fixture;

    await buildElectionContext(fixture);
    await contextGovernance.connect(owner).lockContextGroups(1);

    await contextGovernance.connect(alice).voteGroupRepresentative(1, alice.address);
    await contextGovernance.connect(bob).voteGroupRepresentative(1, alice.address);
    await contextGovernance.connect(carol).voteGroupRepresentative(1, carol.address);
    await contextGovernance.connect(dave).voteGroupRepresentative(1, carol.address);
    await contextGovernance.connect(erin).voteGroupRepresentative(1, frank.address);
    await contextGovernance.connect(frank).voteGroupRepresentative(1, frank.address);

    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 1);
    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 2);
    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 3);

    await contextGovernance.connect(owner).createChildContextFromRepresentatives(
      1,
      "社区提案层",
      "家庭代表进入提案表决层",
      1
    );

    await contextGovernance.connect(alice).createProposal(
      2,
      "更新社区规则",
      "围绕安静时段形成统一社区规则",
      "社区政策 V2：晚上 22:00 后公共区域保持安静。"
    );

    await expect(
      contextGovernance.connect(bob).createProposal(
        2,
        "无资格提案",
        "Bob 不具备该事项身份资格",
        "无效文本"
      )
    ).to.be.revertedWith("not context participant");

    await contextGovernance.connect(alice).voteProposal(2, 1, true);
    await contextGovernance.connect(carol).voteProposal(2, 1, true);

    await expect(contextGovernance.connect(outsider).voteProposal(2, 1, true)).to.be.revertedWith(
      "not context participant"
    );
    await expect(contextGovernance.connect(dave).voteProposal(2, 1, true)).to.be.revertedWith(
      "not context participant"
    );

    await contextGovernance.connect(frank).voteProposal(2, 1, false);
    await contextGovernance.connect(owner).executeProposal(2, 1);

    expect(await governedBox.policyText()).to.equal("社区政策 V2：晚上 22:00 后公共区域保持安静。");
    expect(await governedBox.policyVersion()).to.equal(2n);
  });

  it("stops further representative-election children once the configured terminal target is reached", async function () {
    const fixture = await loadFixture(deployFixture);
    const { owner, alice, bob, carol, dave, erin, frank, contextGovernance } = fixture;

    await contextGovernance.connect(owner).createRootContext(
      "多层代表选举",
      "当代表人数收敛到 2 人后，不再继续下一轮代表选举。",
      0,
      2,
      [alice.address, bob.address, carol.address, dave.address, erin.address, frank.address]
    );

    await contextGovernance.connect(alice).createGroup(1, "第一组");
    await contextGovernance.connect(bob).joinGroup(1, 1);
    await contextGovernance.connect(carol).createGroup(1, "第二组");
    await contextGovernance.connect(dave).joinGroup(1, 2);
    await contextGovernance.connect(erin).createGroup(1, "第三组");
    await contextGovernance.connect(frank).joinGroup(1, 3);

    await contextGovernance.connect(owner).lockContextGroups(1);

    await contextGovernance.connect(alice).voteGroupRepresentative(1, alice.address);
    await contextGovernance.connect(bob).voteGroupRepresentative(1, alice.address);
    await contextGovernance.connect(carol).voteGroupRepresentative(1, carol.address);
    await contextGovernance.connect(dave).voteGroupRepresentative(1, carol.address);
    await contextGovernance.connect(erin).voteGroupRepresentative(1, erin.address);
    await contextGovernance.connect(frank).voteGroupRepresentative(1, erin.address);

    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 1);
    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 2);
    await contextGovernance.connect(owner).finalizeGroupRepresentative(1, 3);

    await contextGovernance.connect(owner).createChildContextFromRepresentatives(
      1,
      "第二轮代表选举",
      "上一轮 3 名代表继续筛选到 2 名。",
      0
    );

    const secondRound = await contextGovernance.getContext(2);
    expect(secondRound.finalRepresentativeTarget).to.equal(2n);

    await contextGovernance.connect(alice).createGroup(2, "甲组");
    await contextGovernance.connect(carol).joinGroup(2, 1);
    await contextGovernance.connect(erin).createGroup(2, "乙组");

    await contextGovernance.connect(owner).lockContextGroups(2);

    await contextGovernance.connect(alice).voteGroupRepresentative(2, alice.address);
    await contextGovernance.connect(carol).voteGroupRepresentative(2, alice.address);
    await contextGovernance.connect(erin).voteGroupRepresentative(2, erin.address);

    await contextGovernance.connect(owner).finalizeGroupRepresentative(2, 1);
    await contextGovernance.connect(owner).finalizeGroupRepresentative(2, 2);

    await expect(
      contextGovernance.connect(owner).createChildContextFromRepresentatives(
        2,
        "不该继续的第三轮",
        "代表人数已经达到终止阈值。",
        0
      )
    ).to.be.revertedWith("terminal target reached");

    await contextGovernance.connect(owner).createChildContextFromRepresentatives(
      2,
      "终局提案层",
      "达到终止阈值后，转入提案表决。",
      1
    );

    const proposalLayer = await contextGovernance.getContext(3);
    expect(proposalLayer.contextType).to.equal(1n);
    expect(proposalLayer.participantCount).to.equal(2n);
  });
});
