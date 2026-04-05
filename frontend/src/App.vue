<script setup>
import { computed, markRaw, ref, shallowRef } from "vue";
import { BrowserProvider, Contract, getAddress } from "ethers";
import AdminPanel from "./components/AdminPanel.vue";
import ContextList from "./components/ContextList.vue";
import ContextDetail from "./components/ContextDetail.vue";
import DashboardPreview from "./components/DashboardPreview.vue";
import OperationRail from "./components/OperationRail.vue";
import memberRegistryArtifact from "./contracts/MemberRegistry.json";
import governedBoxArtifact from "./contracts/GovernedBox.json";
import contextGovernanceArtifact from "./contracts/ContextGovernance.json";
import deployedContracts from "./contracts/deployed.json";

const account = ref("");
const chainId = ref(0);
const networkName = ref("");
const provider = shallowRef(null);
const signer = shallowRef(null);
const contracts = shallowRef(null);
const ownerAddress = ref("");
const memberCount = ref(0);
const isRegistered = ref(false);
const governedBoxState = ref({
  policyText: "",
  policyVersion: 0,
  governance: ""
});
const contexts = ref([]);
const dashboardData = ref(createEmptyDashboardState());
const selectedContextId = ref(0);
const selectedContextDetail = ref(null);
const loading = ref(false);
const notice = ref("请先运行合约部署脚本，并使用 MetaMask 连接到本地 Hardhat 网络。");
const errorMessage = ref("");

const selectedContext = computed(
  () => contexts.value.find((item) => item.id === selectedContextId.value) || null
);
const activePage = ref("dashboard");

function createEmptyDashboardState() {
  return {
    overview: {
      totalMembers: 0,
      totalContexts: 0,
      electionContexts: 0,
      proposalContexts: 0,
      activeContexts: 0,
      completedContexts: 0,
      latestBlock: 0,
      latestBlockTime: 0
    },
    members: [],
    contexts: [],
    activityFeed: [],
    policyHistory: [],
    latestExecution: null
  };
}

const isOwner = computed(() => {
  if (!account.value || !ownerAddress.value) {
    return false;
  }

  return account.value.toLowerCase() === ownerAddress.value.toLowerCase();
});

function shortAddress(value) {
  if (!value) {
    return "";
  }

  return `${value.slice(0, 6)}...${value.slice(-4)}`;
}

function truncateText(value, maxLength = 54) {
  if (!value) {
    return "";
  }

  return value.length > maxLength ? `${value.slice(0, maxLength)}...` : value;
}

function normalizeAddresses(addresses) {
  const normalized = [];
  const invalid = [];
  const duplicates = [];
  const seen = new Set();
  const duplicateSeen = new Set();

  for (const item of addresses) {
    const value = item.trim();
    if (!value) {
      continue;
    }

    try {
      const normalizedAddress = getAddress(value);
      const lowerCased = normalizedAddress.toLowerCase();

      if (seen.has(lowerCased)) {
        if (!duplicateSeen.has(lowerCased)) {
          duplicates.push(normalizedAddress);
          duplicateSeen.add(lowerCased);
        }
        continue;
      }

      seen.add(lowerCased);
      normalized.push(normalizedAddress);
    } catch {
      invalid.push(value);
    }
  }

  return { normalized, invalid, duplicates };
}

async function inspectMembership(addresses) {
  const results = await Promise.all(
    addresses.map(async (address) => ({
      address,
      registered: await contracts.value.memberRegistry.isMember(address)
    }))
  );

  return {
    registered: results.filter((item) => item.registered).map((item) => item.address),
    unregistered: results.filter((item) => !item.registered).map((item) => item.address)
  };
}

function formatAddressSection(title, addresses) {
  if (!addresses.length) {
    return "";
  }

  return `${title}\n${addresses.map((address) => `- ${address}`).join("\n")}`;
}

function combineMessageSections(sections) {
  return sections.filter(Boolean).join("\n\n");
}

function normalizeContext(rawContext, stateTuple) {
  return {
    id: Number(rawContext.id),
    name: rawContext.name,
    description: rawContext.description,
    type: Number(rawContext.contextType),
    parentContextId: Number(rawContext.parentContextId),
    finalRepresentativeTarget: Number(rawContext.finalRepresentativeTarget),
    status: Number(rawContext.status),
    creator: rawContext.creator,
    participantCount: Number(rawContext.participantCount),
    groupCount: Number(rawContext.groupCount),
    electedGroupCount: Number(rawContext.electedGroupCount),
    role: {
      isRegistered: stateTuple[0],
      isParticipant: stateTuple[1],
      groupId: Number(stateTuple[2]),
      isRepresentative: stateTuple[3]
    }
  };
}

function toContextDetail(snapshot) {
  if (!snapshot) {
    return null;
  }

  return {
    participants: snapshot.participants,
    representatives: snapshot.representatives,
    groups: snapshot.groups.map((group) => ({
      id: group.id,
      contextId: group.contextId,
      name: group.name,
      creator: group.creator,
      locked: group.locked,
      memberCount: group.memberCount,
      representative: group.representative,
      representativeFinalized: group.representativeFinalized,
      members: group.members
    })),
    proposal: snapshot.proposal
      ? {
          id: snapshot.proposal.id,
          title: snapshot.proposal.title,
          description: snapshot.proposal.description,
          proposer: snapshot.proposal.proposer,
          proposedPolicyText: snapshot.proposal.proposedPolicyText,
          yesVotes: snapshot.proposal.yesVotes,
          noVotes: snapshot.proposal.noVotes,
          executed: snapshot.proposal.executed
        }
      : null,
    proposalVoteSubmitted: snapshot.proposal?.voteSubmitted ?? false,
    groupVoteSubmitted: snapshot.viewerGroupVoteSubmitted
  };
}

function formatDashboardEvent(type, log, block) {
  const args = log.args || {};
  const blockNumber = Number(log.blockNumber || 0);
  const logIndex = Number(log.index ?? 0);
  const blockTime = block?.timestamp ? Number(block.timestamp) * 1000 : 0;
  const record = {
    id: `${type}-${log.transactionHash}-${logIndex}`,
    type,
    title: "",
    detail: "",
    tone: "default",
    blockNumber,
    blockTime,
    logIndex,
    txHash: log.transactionHash || "",
    contextId: null,
    groupId: null,
    proposalId: null,
    version: null,
    policyText: ""
  };

  switch (type) {
    case "member-added":
      return {
        ...record,
        title: `新增全局成员 ${shortAddress(args.member)}`,
        detail: "地址已进入 MemberRegistry，全局成员资格成立。",
        tone: "good"
      };
    case "context-created":
      return {
        ...record,
        title: `创建事项 #${Number(args.contextId)}：${args.name}`,
        detail: Number(args.parentContextId) === 0 ? "创建根事项并写入参与者范围。" : "事项已写入链上。",
        tone: "primary",
        contextId: Number(args.contextId)
      };
    case "child-context-created":
      return {
        ...record,
        title: `事项 #${Number(args.parentContextId)} 生成子事项 #${Number(args.childContextId)}`,
        detail: "上一层代表被显式带入下一层事项，身份不会自动继承。",
        tone: "accent",
        contextId: Number(args.childContextId)
      };
    case "group-created":
      return {
        ...record,
        title: `事项 #${Number(args.contextId)} 创建小组 #${Number(args.groupId)}`,
        detail: `${args.name} 由 ${shortAddress(args.creator)} 发起。`,
        tone: "primary",
        contextId: Number(args.contextId),
        groupId: Number(args.groupId)
      };
    case "group-joined":
      return {
        ...record,
        title: `成员加入事项 #${Number(args.contextId)} 的小组 #${Number(args.groupId)}`,
        detail: `${shortAddress(args.member)} 已进入当前事项的小组结构。`,
        tone: "primary",
        contextId: Number(args.contextId),
        groupId: Number(args.groupId)
      };
    case "groups-locked":
      return {
        ...record,
        title: `事项 #${Number(args.contextId)} 锁定小组`,
        detail: "组队阶段结束，事项进入组内代表投票阶段。",
        tone: "warn",
        contextId: Number(args.contextId)
      };
    case "representative-vote":
      return {
        ...record,
        title: `事项 #${Number(args.contextId)} 小组 #${Number(args.groupId)} 完成一笔代表投票`,
        detail: `${shortAddress(args.voter)} -> ${shortAddress(args.candidate)}`,
        tone: "accent",
        contextId: Number(args.contextId),
        groupId: Number(args.groupId)
      };
    case "representative-finalized":
      return {
        ...record,
        title: `事项 #${Number(args.contextId)} 小组 #${Number(args.groupId)} 确认代表`,
        detail: `代表地址为 ${shortAddress(args.representative)}。`,
        tone: "good",
        contextId: Number(args.contextId),
        groupId: Number(args.groupId)
      };
    case "context-completed":
      return {
        ...record,
        title: `事项 #${Number(args.contextId)} 已完成`,
        detail: "当前事项生命周期闭合，可继续生成下一层或查看治理结果。",
        tone: "good",
        contextId: Number(args.contextId)
      };
    case "proposal-created":
      return {
        ...record,
        title: `事项 #${Number(args.contextId)} 创建提案 #${Number(args.proposalId)}`,
        detail: `提案发起人：${shortAddress(args.proposer)}。`,
        tone: "primary",
        contextId: Number(args.contextId),
        proposalId: Number(args.proposalId)
      };
    case "proposal-vote":
      return {
        ...record,
        title: `事项 #${Number(args.contextId)} 提案 #${Number(args.proposalId)} 新增一票`,
        detail: `${shortAddress(args.voter)} 投出 ${args.support ? "赞成" : "反对"}。`,
        tone: args.support ? "good" : "danger",
        contextId: Number(args.contextId),
        proposalId: Number(args.proposalId)
      };
    case "proposal-executed":
      return {
        ...record,
        title: `事项 #${Number(args.contextId)} 执行提案 #${Number(args.proposalId)}`,
        detail: `新政策文本：${truncateText(args.newPolicyText, 80)}`,
        tone: "good",
        contextId: Number(args.contextId),
        proposalId: Number(args.proposalId),
        policyText: args.newPolicyText
      };
    case "policy-updated":
      return {
        ...record,
        title: `GovernedBox 更新到政策版本 ${Number(args.policyVersion)}`,
        detail: truncateText(args.policyText, 80),
        tone: "good",
        version: Number(args.policyVersion),
        policyText: args.policyText
      };
    default:
      return record;
  }
}

async function loadActivityFeed() {
  const eventDescriptors = [
    {
      type: "member-added",
      contract: contracts.value.memberRegistry,
      filter: contracts.value.memberRegistry.filters.MemberAdded()
    },
    {
      type: "context-created",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.ContextCreated()
    },
    {
      type: "child-context-created",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.ChildContextCreated()
    },
    {
      type: "group-created",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.GroupCreated()
    },
    {
      type: "group-joined",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.GroupJoined()
    },
    {
      type: "groups-locked",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.ContextGroupsLocked()
    },
    {
      type: "representative-vote",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.RepresentativeVoteCast()
    },
    {
      type: "representative-finalized",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.RepresentativeFinalized()
    },
    {
      type: "context-completed",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.ContextCompleted()
    },
    {
      type: "proposal-created",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.ProposalCreated()
    },
    {
      type: "proposal-vote",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.ProposalVoteCast()
    },
    {
      type: "proposal-executed",
      contract: contracts.value.contextGovernance,
      filter: contracts.value.contextGovernance.filters.ProposalExecuted()
    },
    {
      type: "policy-updated",
      contract: contracts.value.governedBox,
      filter: contracts.value.governedBox.filters.PolicyUpdated()
    }
  ];

  const eventGroups = await Promise.all(
    eventDescriptors.map(async (descriptor) => {
      const logs = await descriptor.contract.queryFilter(descriptor.filter);
      return logs.map((log) => ({ type: descriptor.type, log }));
    })
  );
  const entries = eventGroups.flat();
  const latestBlockNumber = await provider.value.getBlockNumber();
  const uniqueBlocks = [...new Set(entries.map((item) => Number(item.log.blockNumber || 0)).filter(Boolean))];
  const blocks = new Map(
    await Promise.all(
      uniqueBlocks.map(async (blockNumber) => [blockNumber, await provider.value.getBlock(blockNumber)])
    )
  );
  const latestBlock = latestBlockNumber ? await provider.value.getBlock(latestBlockNumber) : null;
  const activityFeed = entries
    .map((item) => formatDashboardEvent(item.type, item.log, blocks.get(Number(item.log.blockNumber || 0))))
    .sort((left, right) => {
      if (right.blockNumber !== left.blockNumber) {
        return right.blockNumber - left.blockNumber;
      }

      return right.logIndex - left.logIndex;
    });

  return {
    activityFeed,
    latestBlockNumber,
    latestBlockTime: latestBlock?.timestamp ? Number(latestBlock.timestamp) * 1000 : 0
  };
}

async function loadContextSnapshot(context) {
  const governance = contracts.value.contextGovernance;
  const participants = await governance.getContextParticipants(context.id);
  const representatives = await governance.getRepresentatives(context.id);
  const participantStates = await Promise.all(
    participants.map(async (participant) => {
      const stateTuple = await governance.getAccountContextState(context.id, participant);

      return {
        address: participant,
        isRegistered: stateTuple[0],
        isParticipant: stateTuple[1],
        groupId: Number(stateTuple[2]),
        isRepresentative: stateTuple[3],
        hasVoted: false
      };
    })
  );
  const participantIndex = new Map(
    participantStates.map((item) => [item.address.toLowerCase(), item])
  );
  const groups = [];
  let viewerGroupVoteSubmitted = false;
  let totalElectionVotes = 0;

  if (context.type === 0) {
    for (let groupId = 1; groupId <= context.groupCount; groupId++) {
      const group = await governance.getGroup(context.id, groupId);
      const members = await governance.getGroupMembers(context.id, groupId);
      const voterStates = await Promise.all(
        members.map(async (member) => ({
          address: member,
          voted: await governance.hasVotedInGroup(context.id, groupId, member)
        }))
      );
      const voteCount = voterStates.filter((item) => item.voted).length;
      totalElectionVotes += voteCount;

      for (const voterState of voterStates) {
        const snapshot = participantIndex.get(voterState.address.toLowerCase());
        if (snapshot) {
          snapshot.hasVoted = voterState.voted;
        }
      }

      if (context.role.groupId === groupId) {
        viewerGroupVoteSubmitted = voterStates.some(
          (item) => item.address.toLowerCase() === account.value.toLowerCase() && item.voted
        );
      }

      groups.push({
        id: Number(group.id),
        contextId: Number(group.contextId),
        name: group.name,
        creator: group.creator,
        locked: group.locked,
        memberCount: Number(group.memberCount),
        representative: group.representative,
        representativeFinalized: group.representativeFinalized,
        members,
        voterStates,
        voteCount,
        pendingVotes: Number(group.memberCount) - voteCount
      });
    }
  }

  let proposal = null;

  if (context.type === 1) {
    const proposalCount = Number(await governance.proposalCountForContext(context.id));

    if (proposalCount > 0) {
      const rawProposal = await governance.getProposal(context.id, 1);
      const voterStates = await Promise.all(
        participants.map(async (participant) => ({
          address: participant,
          voted: await governance.hasVotedOnProposal(context.id, 1, participant)
        }))
      );

      for (const voterState of voterStates) {
        const snapshot = participantIndex.get(voterState.address.toLowerCase());
        if (snapshot) {
          snapshot.hasVoted = voterState.voted;
        }
      }

      proposal = {
        id: Number(rawProposal.id),
        title: rawProposal.title,
        description: rawProposal.description,
        proposer: rawProposal.proposer,
        proposedPolicyText: rawProposal.proposedPolicyText,
        yesVotes: Number(rawProposal.yesVotes),
        noVotes: Number(rawProposal.noVotes),
        executed: rawProposal.executed,
        totalVotes: Number(rawProposal.yesVotes) + Number(rawProposal.noVotes),
        pendingVotes: context.participantCount - (Number(rawProposal.yesVotes) + Number(rawProposal.noVotes)),
        voteSubmitted: voterStates.some(
          (item) => item.address.toLowerCase() === account.value.toLowerCase() && item.voted
        ),
        voterStates
      };
    }
  }

  return {
    ...context,
    participants,
    representatives,
    participantStates,
    groups,
    groupedParticipantCount: participantStates.filter((item) => item.groupId).length,
    totalElectionVotes,
    viewerGroupVoteSubmitted,
    proposal,
    children: []
  };
}

async function loadDashboardState(contextItems) {
  const [members, activityMeta, snapshots] = await Promise.all([
    contracts.value.memberRegistry.getMembers(),
    loadActivityFeed(),
    Promise.all(contextItems.map((context) => loadContextSnapshot(context)))
  ]);

  const snapshotIndex = new Map(snapshots.map((item) => [item.id, item]));
  for (const snapshot of snapshots) {
    if (snapshot.parentContextId && snapshotIndex.has(snapshot.parentContextId)) {
      snapshotIndex.get(snapshot.parentContextId).children.push(snapshot.id);
    }
  }

  const policyHistory = activityMeta.activityFeed
    .filter((item) => item.type === "policy-updated")
    .map((item) => ({
      id: item.id,
      version: item.version,
      title: item.title,
      policyText: item.policyText,
      blockNumber: item.blockNumber,
      blockTime: item.blockTime,
      txHash: item.txHash
    }));
  const latestExecutionEvent = activityMeta.activityFeed.find((item) => item.type === "proposal-executed") || null;
  const latestExecutionContext = latestExecutionEvent
    ? snapshots.find((item) => item.id === latestExecutionEvent.contextId) || null
    : null;

  return {
    overview: {
      totalMembers: members.length,
      totalContexts: contextItems.length,
      electionContexts: contextItems.filter((item) => item.type === 0).length,
      proposalContexts: contextItems.filter((item) => item.type === 1).length,
      activeContexts: contextItems.filter((item) => item.status !== 3).length,
      completedContexts: contextItems.filter((item) => item.status === 3).length,
      latestBlock: activityMeta.latestBlockNumber,
      latestBlockTime: activityMeta.latestBlockTime
    },
    members,
    contexts: snapshots,
    activityFeed: activityMeta.activityFeed,
    policyHistory,
    latestExecution: latestExecutionEvent
      ? {
          ...latestExecutionEvent,
          contextName: latestExecutionContext?.name || "",
          proposalTitle: latestExecutionContext?.proposal?.title || "",
          yesVotes: latestExecutionContext?.proposal?.yesVotes ?? 0,
          noVotes: latestExecutionContext?.proposal?.noVotes ?? 0
        }
      : null
  };
}

function syncSelectedContext(contextItems, nextDashboardState) {
  if (!contextItems.length) {
    selectedContextId.value = 0;
    selectedContextDetail.value = null;
    return;
  }

  const hasCurrentSelection = contextItems.some((item) => item.id === selectedContextId.value);
  const nextSelectedId = hasCurrentSelection ? selectedContextId.value : contextItems[0].id;
  selectedContextId.value = nextSelectedId;
  selectedContextDetail.value = toContextDetail(
    nextDashboardState.contexts.find((item) => item.id === nextSelectedId) || null
  );
}

async function connectWallet() {
  if (!window.ethereum) {
    setError("未检测到 MetaMask，请先安装浏览器钱包。");
    return;
  }

  if (!deployedContracts.contextGovernance || !memberRegistryArtifact.abi.length) {
    setError("尚未检测到部署后的 ABI 或地址，请先执行部署脚本。");
    return;
  }

  try {
    clearMessages();
    const browserProvider = new BrowserProvider(window.ethereum);
    await browserProvider.send("eth_requestAccounts", []);
    const activeSigner = await browserProvider.getSigner();
    const network = await browserProvider.getNetwork();
    const activeAccount = await activeSigner.getAddress();

    provider.value = markRaw(browserProvider);
    signer.value = markRaw(activeSigner);
    account.value = activeAccount;
    chainId.value = Number(network.chainId);
    networkName.value = network.name;

    contracts.value = markRaw({
      memberRegistry: markRaw(new Contract(
        deployedContracts.memberRegistry,
        memberRegistryArtifact.abi,
        activeSigner
      )),
      governedBox: markRaw(new Contract(
        deployedContracts.governedBox,
        governedBoxArtifact.abi,
        activeSigner
      )),
      contextGovernance: markRaw(new Contract(
        deployedContracts.contextGovernance,
        contextGovernanceArtifact.abi,
        activeSigner
      ))
    });

    await refreshAll();
    notice.value = "钱包已连接，监控控制台与业务操作页都将直接读取链上状态。";
  } catch (error) {
    setError(parseError(error));
  }
}

async function refreshAll() {
  if (!contracts.value || !account.value) {
    return;
  }

  loading.value = true;
  clearMessages();

  try {
    ownerAddress.value = await contracts.value.memberRegistry.owner();
    memberCount.value = Number(await contracts.value.memberRegistry.memberCount());
    isRegistered.value = await contracts.value.memberRegistry.isMember(account.value);

    governedBoxState.value = {
      policyText: await contracts.value.governedBox.policyText(),
      policyVersion: Number(await contracts.value.governedBox.policyVersion()),
      governance: await contracts.value.governedBox.governance()
    };

    const contextItems = await loadContexts();
    const nextDashboardState = await loadDashboardState(contextItems);
    dashboardData.value = nextDashboardState;
    syncSelectedContext(contextItems, nextDashboardState);
  } catch (error) {
    setError(parseError(error));
  } finally {
    loading.value = false;
  }
}

async function loadContexts() {
  const contextCount = Number(await contracts.value.contextGovernance.contextCount());
  const items = [];

  for (let contextId = 1; contextId <= contextCount; contextId++) {
    const rawContext = await contracts.value.contextGovernance.getContext(contextId);
    const stateTuple = await contracts.value.contextGovernance.getAccountContextState(
      contextId,
      account.value
    );

    items.push(normalizeContext(rawContext, stateTuple));
  }

  contexts.value = items;
  return items;
}

async function selectContext(contextId) {
  selectedContextId.value = contextId;
  selectedContextDetail.value = toContextDetail(
    dashboardData.value.contexts.find((item) => item.id === contextId) || null
  );
}

async function sendTransaction(executor, successMessage, refreshContextId = selectedContextId.value) {
  if (!contracts.value) {
    return;
  }

  loading.value = true;
  clearMessages();

  try {
    const tx = await executor();
    await tx.wait();
    notice.value = successMessage;
    await refreshAll();
    if (refreshContextId) {
      await selectContext(refreshContextId);
    }
  } catch (error) {
    setError(parseError(error));
  } finally {
    loading.value = false;
  }
}

async function registerMembers(addresses) {
  if (!contracts.value) {
    setError("请先连接钱包。");
    return;
  }

  if (!addresses.length) {
    setError("请至少输入一个成员地址。");
    return;
  }

  const { normalized, invalid, duplicates } = normalizeAddresses(addresses);

  if (invalid.length) {
    setError(
      combineMessageSections([
        formatAddressSection("以下成员地址格式无效，请修正后再提交：", invalid),
        formatAddressSection("以下重复输入已被识别：", duplicates)
      ])
    );
    return;
  }

  if (!normalized.length) {
    setError("请至少输入一个有效成员地址。");
    return;
  }

  const { registered, unregistered } = await inspectMembership(normalized);

  if (!unregistered.length) {
    notice.value = combineMessageSections([
      "本次输入的地址都已经是成员，无需重复添加。",
      formatAddressSection("以下地址已存在：", registered),
      formatAddressSection("以下重复输入已自动忽略：", duplicates)
    ]);
    errorMessage.value = "";
    return;
  }

  await sendTransaction(
    () => contracts.value.memberRegistry.addMembers(unregistered),
    combineMessageSections([
      `已添加 ${unregistered.length} 个新成员。`,
      formatAddressSection("以下地址已存在，已自动跳过：", registered),
      formatAddressSection("以下重复输入已自动忽略：", duplicates)
    ]),
    selectedContextId.value
  );
}

async function createRootContext(payload) {
  if (!contracts.value) {
    setError("请先连接钱包。");
    return;
  }

  if (!payload.name || !payload.participants.length) {
    setError("请填写事项名称并提供至少一个参与者地址。");
    return;
  }

  const { normalized, invalid, duplicates } = normalizeAddresses(payload.participants);

  if (invalid.length) {
    setError(
      combineMessageSections([
        formatAddressSection("以下参与者地址格式无效，请修正后再创建事项：", invalid),
        formatAddressSection("以下重复输入已被识别：", duplicates)
      ])
    );
    return;
  }

  if (!normalized.length) {
    setError("请至少输入一个有效参与者地址。");
    return;
  }

  if (payload.type === 0 && (!payload.finalRepresentativeTarget || payload.finalRepresentativeTarget < 1)) {
    setError("代表选举事项必须设置大于等于 1 的终止代表人数。");
    return;
  }

  const { unregistered } = await inspectMembership(normalized);

  if (unregistered.length) {
    setError(
      combineMessageSections([
        "创建失败：参与者必须先是已注册成员。",
        formatAddressSection("以下参与者尚未注册：", unregistered),
        formatAddressSection("以下重复输入已自动忽略：", duplicates)
      ])
    );
    return;
  }

  await sendTransaction(
    () =>
      contracts.value.contextGovernance.createRootContext(
        payload.name,
        payload.description,
        payload.type,
        payload.finalRepresentativeTarget || 0,
        normalized
      ),
    combineMessageSections([
      payload.type === 0
        ? `已创建根事项：${payload.name}（终止代表人数 ${payload.finalRepresentativeTarget}）`
        : `已创建根事项：${payload.name}`,
      formatAddressSection("以下重复输入已自动忽略：", duplicates)
    ])
  );
}

async function createGroup(payload) {
  await sendTransaction(
    () => contracts.value.contextGovernance.createGroup(payload.contextId, payload.name),
    `已创建小组：${payload.name}`,
    payload.contextId
  );
}

async function joinGroup(payload) {
  await sendTransaction(
    () => contracts.value.contextGovernance.joinGroup(payload.contextId, payload.groupId),
    `已加入小组 #${payload.groupId}`,
    payload.contextId
  );
}

async function lockGroups(contextId) {
  await sendTransaction(
    () => contracts.value.contextGovernance.lockContextGroups(contextId),
    `事项 #${contextId} 已锁定小组并进入组内选举阶段。`,
    contextId
  );
}

async function voteRepresentative(payload) {
  await sendTransaction(
    () => contracts.value.contextGovernance.voteGroupRepresentative(payload.contextId, payload.candidate),
    `已向候选人 ${shortAddress(payload.candidate)} 投票。`,
    payload.contextId
  );
}

async function finalizeGroup(payload) {
  await sendTransaction(
    () => contracts.value.contextGovernance.finalizeGroupRepresentative(payload.contextId, payload.groupId),
    `已确认小组 #${payload.groupId} 的代表。`,
    payload.contextId
  );
}

async function createChildContext(payload) {
  await sendTransaction(
    () =>
      contracts.value.contextGovernance.createChildContextFromRepresentatives(
        payload.parentContextId,
        payload.name,
        payload.description,
        payload.type
      ),
    `已创建下一层事项：${payload.name}`
  );
}

async function createProposal(payload) {
  await sendTransaction(
    () =>
      contracts.value.contextGovernance.createProposal(
        payload.contextId,
        payload.title,
        payload.description,
        payload.proposedPolicyText
      ),
    `已创建提案：${payload.title}`,
    payload.contextId
  );
}

async function voteProposal(payload) {
  await sendTransaction(
    () =>
      contracts.value.contextGovernance.voteProposal(
        payload.contextId,
        payload.proposalId,
        payload.support
      ),
    payload.support ? "已投出赞成票。" : "已投出反对票。",
    payload.contextId
  );
}

async function executeProposal(payload) {
  await sendTransaction(
    () => contracts.value.contextGovernance.executeProposal(payload.contextId, payload.proposalId),
    "提案已执行，GovernedBox 状态已更新。",
    payload.contextId
  );
}

function clearMessages() {
  errorMessage.value = "";
}

function setError(message) {
  errorMessage.value = message;
  notice.value = "";
}

function parseError(error) {
  if (error?.shortMessage) {
    return error.shortMessage;
  }

  if (error?.reason) {
    return error.reason;
  }

  if (error?.message) {
    return error.message;
  }

  return "操作失败，请查看控制台。";
}
</script>

<template>
  <main class="app-shell">
    <section class="hero">
      <h1>事项级身份治理平台</h1>
      <p>治理的核心不是代币，而是围绕具体事项确认谁有资格以什么身份参与决策。</p>
      <div class="view-switch">
        <button
          type="button"
          class="ghost"
          :class="{ 'is-active': activePage === 'dashboard' }"
          @click="activePage = 'dashboard'"
        >
          管理工作台预览
        </button>
        <button
          type="button"
          class="ghost"
          :class="{ 'is-active': activePage === 'operate' }"
          @click="activePage = 'operate'"
        >
          业务操作页
        </button>
      </div>
      <p class="hero-hint">
        当前新增页面以布局、模块分区和展示层级为主，后续可以再逐步接入时间窗口、倒计时和流程追踪数据。
      </p>
    </section>

    <DashboardPreview
      v-if="activePage === 'dashboard'"
      :dashboard-data="dashboardData"
      :selected-context-id="selectedContextId"
      :policy-version="governedBoxState.policyVersion"
      :policy-text="governedBoxState.policyText"
      :governance-address="governedBoxState.governance"
      :account="account"
      :network-name="networkName"
      :chain-id="chainId"
      :loading="loading"
      @select-context="selectContext"
      @refresh="refreshAll"
    />

    <template v-else>
      <section class="card operations-toolbar">
        <div class="operations-toolbar-copy">
          <h2>业务操作页</h2>
          <p class="card-subtitle">左侧选事项，中间看结构，右侧执行当前可做的链上动作。</p>
        </div>
        <div class="operations-toolbar-status">
          <span class="tag" :class="account ? 'good' : 'danger'">
            {{ account ? "钱包已连接" : "钱包未连接" }}
          </span>
          <span class="tag">{{ networkName || "unknown" }}</span>
          <span class="tag">Chain ID {{ chainId || "-" }}</span>
          <span class="tag" :class="isRegistered ? 'good' : 'danger'">
            {{ isRegistered ? "已注册成员" : "未注册成员" }}
          </span>
          <span class="tag" :class="isOwner ? 'warn' : ''">
            {{ isOwner ? "当前为管理员" : "当前不是管理员" }}
          </span>
          <span class="tag">政策版本 {{ governedBoxState.policyVersion }}</span>
        </div>
        <div class="operations-toolbar-actions">
          <button type="button" @click="connectWallet">{{ account ? "重新连接钱包" : "连接钱包" }}</button>
        </div>
      </section>

      <details class="operations-admin-shell" :open="!contexts.length">
        <summary>全局管理</summary>
        <AdminPanel
          :connected="Boolean(account)"
          :is-owner="isOwner"
          @register-members="registerMembers"
          @create-root-context="createRootContext"
        />
      </details>

      <div v-if="notice" class="notice">{{ notice }}</div>
      <div v-if="errorMessage" class="notice error">{{ errorMessage }}</div>
      <div v-if="loading" class="notice">链上数据加载中，请稍候...</div>

      <section class="operations-grid">
        <div class="operations-column operations-column-left">
          <ContextList
            :contexts="contexts"
            :selected-id="selectedContextId"
            @select="selectContext"
          />
        </div>
        <div class="operations-column operations-column-main">
          <ContextDetail
            :context="selectedContext"
            :detail="selectedContextDetail"
            :account="account"
          />
        </div>
        <div class="operations-column operations-column-right">
          <OperationRail
            :context="selectedContext"
            :detail="selectedContextDetail"
            :account="account"
            :is-owner="isOwner"
            @create-group="createGroup"
            @join-group="joinGroup"
            @lock-groups="lockGroups"
            @vote-representative="voteRepresentative"
            @finalize-group="finalizeGroup"
            @create-child-context="createChildContext"
            @create-proposal="createProposal"
            @vote-proposal="voteProposal"
            @execute-proposal="executeProposal"
          />
        </div>
      </section>
    </template>
  </main>
</template>
