<script setup>
import { computed, ref, watch } from "vue";

const props = defineProps({
  context: {
    type: Object,
    default: null
  },
  detail: {
    type: Object,
    default: null
  },
  account: {
    type: String,
    default: ""
  },
  isOwner: {
    type: Boolean,
    default: false
  }
});

const emit = defineEmits([
  "create-group",
  "join-group",
  "lock-groups",
  "vote-representative",
  "finalize-group",
  "create-child-context",
  "create-proposal",
  "vote-proposal",
  "execute-proposal"
]);

const groupName = ref("");
const joinGroupId = ref("");
const candidateAddress = ref("");
const childName = ref("");
const childDescription = ref("");
const childType = ref("0");
const proposalTitle = ref("");
const proposalDescription = ref("");
const proposalPolicyText = ref("");
const checklistExpanded = ref(false);

const canManageContext = computed(() => {
  if (!props.context || !props.account) {
    return false;
  }

  return props.isOwner || props.context.creator.toLowerCase() === props.account.toLowerCase();
});

const myGroup = computed(() => {
  if (!props.detail || !props.context?.role?.groupId) {
    return null;
  }

  return props.detail.groups.find((group) => group.id === props.context.role.groupId) || null;
});

const pendingGroups = computed(() => {
  if (!props.detail) {
    return [];
  }

  return props.detail.groups.filter((group) => !group.representativeFinalized);
});

const electionThresholdReached = computed(() => {
  if (!props.context || !props.detail || props.context.type !== 0) {
    return false;
  }

  return props.detail.representatives.length <= props.context.finalRepresentativeTarget;
});

const actionHints = computed(() => {
  if (!props.context) {
    return [];
  }

  if (props.context.type === 0) {
    return [
      {
        title: "1. 确认参与资格",
        description: props.context.role.isParticipant ? "当前账户具备本事项参与资格。" : "当前账户不在该事项参与者名单中。"
      },
      {
        title: "2. 组队或选组",
        description: props.context.status === 0 ? "组队阶段可创建小组或加入现有小组。" : "当前事项已离开组队阶段。"
      },
      {
        title: "3. 锁组并投票",
        description: props.context.status >= 1 ? "可以在已锁定小组中完成代表投票。" : "需要管理员先锁定小组。"
      },
      {
        title: "4. 确认代表或生成子事项",
        description: props.context.status === 3
          ? electionThresholdReached.value
            ? `当前代表人数已收敛到 ${props.detail?.representatives.length || 0}，已经达到终止阈值。此时可以停止，或转入提案表决。`
            : "代表确认完成后，可以继续发起下一层事项。"
          : "等待各组代表确认结束。"
      }
    ];
  }

  return [
    {
      title: "1. 创建提案",
      description: !props.detail?.proposal ? "当前事项还没有提案，可以发起一个链上提案。" : "当前已有提案。"
    },
    {
      title: "2. 事项内投票",
      description: props.context.role.isParticipant ? "只有本事项参与者可以进行投票。" : "当前账户没有该事项投票资格。"
    },
    {
      title: "3. 执行结果落链",
      description: props.detail?.proposal?.executed ? "提案已经执行并写入 GovernedBox。" : "提案通过后可执行并落链。"
    }
  ];
});

const currentActionHint = computed(() => {
  if (!props.context) {
    return null;
  }

  if (props.context.type === 0) {
    if (!props.context.role.isParticipant) {
      return {
        title: "当前焦点：参与资格",
        description: "当前账户不在该事项参与者名单中，暂时不能继续参与后续链上动作。"
      };
    }

    if (props.context.status === 0) {
      if (!props.context.role.groupId) {
        return {
          title: "当前焦点：组队或选组",
          description: "当前处于组队阶段，先创建小组或加入现有小组，再进入后续流程。"
        };
      }

      return {
        title: "当前焦点：等待锁组",
        description: canManageContext.value
          ? "当前已经有人入组，可以锁定全部小组并推进到组内选举。"
          : "你已经入组，接下来等待管理员锁定小组。"
      };
    }

    if (props.context.status >= 1 && props.context.status < 3) {
      if (props.context.role.groupId && !props.detail?.groupVoteSubmitted) {
        return {
          title: "当前焦点：组内代表投票",
          description: "当前账户已经入组，下一步是在本组内投出代表。"
        };
      }

      if (pendingGroups.value.length && canManageContext.value) {
        return {
          title: "当前焦点：确认各组代表",
          description: "还有小组的代表尚未确认，管理员可以在这里逐组完成确认。"
        };
      }

      return {
        title: "当前焦点：等待链上推进",
        description: "当前事项正在推进中，等待投票结果和代表确认完成。"
      };
    }

    return {
      title: "当前焦点：生成子事项或结束",
      description: electionThresholdReached.value
        ? `当前代表人数已经达到终止阈值（${props.context.finalRepresentativeTarget}），不能再继续代表选举；你可以结束在这里，或者转入提案表决。`
        : "当前事项已经完成，可按需要发起下一层事项，或者把它当作最终结果保留。"
    };
  }

  if (!props.detail?.proposal) {
    return {
      title: "当前焦点：创建提案",
      description: "当前事项还没有提案，可以先发起一个链上提案。"
    };
  }

  if (!props.context.role.isParticipant) {
    return {
      title: "当前焦点：投票资格",
      description: "当前账户不在该事项参与者名单中，因此只能查看，不能参与提案投票。"
    };
  }

  if (!props.detail.proposal.executed) {
    if ((props.detail.proposal.totalVotes || 0) < props.context.participantCount) {
      return {
        title: "当前焦点：事项内投票",
        description: "提案已经创建，下一步是由本事项参与者完成投票。"
      };
    }

    return {
      title: "当前焦点：执行提案",
      description: "投票结果已经形成，满足条件后可以执行并把结果写入 GovernedBox。"
    };
  }

  return {
    title: "当前焦点：结果已落链",
    description: "提案已经执行完成，当前事项的结果已经写入链上状态。"
  };
});

watch(
  () => props.context?.id,
  () => {
    checklistExpanded.value = false;
    childType.value = electionThresholdReached.value ? "1" : "0";
  }
);

watch(electionThresholdReached, (value) => {
  if (value && childType.value === "0") {
    childType.value = "1";
  }
});

function submitCreateGroup() {
  emit("create-group", {
    contextId: props.context.id,
    name: groupName.value.trim()
  });
  groupName.value = "";
}

function submitJoinGroup() {
  emit("join-group", {
    contextId: props.context.id,
    groupId: Number(joinGroupId.value)
  });
  joinGroupId.value = "";
}

function submitVoteRepresentative() {
  emit("vote-representative", {
    contextId: props.context.id,
    candidate: candidateAddress.value.trim()
  });
}

function submitCreateChildContext() {
  emit("create-child-context", {
    parentContextId: props.context.id,
    name: childName.value.trim(),
    description: childDescription.value.trim(),
    type: Number(childType.value)
  });
  childName.value = "";
  childDescription.value = "";
  childType.value = "0";
}

function submitProposal() {
  emit("create-proposal", {
    contextId: props.context.id,
    title: proposalTitle.value.trim(),
    description: proposalDescription.value.trim(),
    proposedPolicyText: proposalPolicyText.value.trim()
  });
  proposalTitle.value = "";
  proposalDescription.value = "";
  proposalPolicyText.value = "";
}
</script>

<template>
  <section class="card operations-rail-card">
    <div v-if="!context || !detail" class="empty">
      先从左侧选择一个事项，这里会自动显示当前可执行的链上操作。
    </div>

    <div v-else class="stack">
      <div class="operations-rail-header">
        <div class="inline operations-rail-context-tags">
          <span class="tag">事项 #{{ context.id }}</span>
          <span class="tag">{{ context.parentContextId ? `父事项 #${context.parentContextId}` : "根事项" }}</span>
          <span class="tag">{{ context.type === 0 ? "代表选举" : "提案表决" }}</span>
          <span v-if="context.type === 0" class="tag">终止到 {{ context.finalRepresentativeTarget }} 位代表</span>
          <span class="tag" :class="context.status === 3 ? 'good' : 'warn'">
            {{ context.status === 3 ? "已完成" : "进行中" }}
          </span>
        </div>
        <div>
          <h2>当前事项操作</h2>
          <strong class="operations-rail-title">{{ context.name || "未命名事项" }}</strong>
          <p class="card-subtitle">你现在操作的是这个事项，右侧只保留它当前可执行的链上动作。</p>
        </div>
      </div>

      <div class="operation-checklist-shell">
        <button
          type="button"
          class="operation-checklist-toggle"
          :aria-expanded="checklistExpanded"
          @click="checklistExpanded = !checklistExpanded"
        >
          <div class="stack">
            <span class="operation-checklist-label">当前流程提醒</span>
            <strong>{{ currentActionHint?.title || "当前焦点" }}</strong>
            <span class="muted">
              {{ currentActionHint?.description || "点击展开后查看完整步骤。" }}
            </span>
            <span class="operation-checklist-link">展开查看全部步骤</span>
          </div>
          <span class="operation-chevron" :class="{ open: checklistExpanded }" aria-hidden="true">⌄</span>
        </button>

        <div v-if="checklistExpanded" class="operation-checklist">
          <article v-for="item in actionHints" :key="item.title" class="operation-hint-card">
            <strong>{{ item.title }}</strong>
            <span class="muted">{{ item.description }}</span>
          </article>
        </div>
      </div>

      <template v-if="context.type === 0">
        <div class="form-block stack">
          <h3>组队与小组管理</h3>
          <template v-if="context.status === 0 && context.role.isParticipant">
            <div v-if="!context.role.groupId" class="stack">
              <div>
                <div class="label">新建小组名称</div>
                <input v-model="groupName" placeholder="例如：第一组 / 家庭 A 组" />
              </div>
              <button @click="submitCreateGroup" :disabled="!groupName.trim()">创建并加入小组</button>
            </div>

            <div v-if="!context.role.groupId && detail.groups.length" class="stack">
              <div>
                <div class="label">加入现有小组</div>
                <select v-model="joinGroupId">
                  <option value="">请选择小组</option>
                  <option v-for="group in detail.groups" :key="group.id" :value="group.id">
                    #{{ group.id }} - {{ group.name }}
                  </option>
                </select>
              </div>
              <button class="secondary" @click="submitJoinGroup" :disabled="!joinGroupId">加入小组</button>
            </div>

            <div v-if="context.role.groupId" class="muted">当前账户已经在该事项中加入了一个小组。</div>
          </template>
          <div v-else class="muted">当前账户不在组队阶段或不具备组队资格。</div>

          <button
            v-if="context.status === 0 && canManageContext"
            class="ghost"
            @click="emit('lock-groups', context.id)"
          >
            锁定全部小组并进入组内选举
          </button>
        </div>

        <div class="form-block stack">
          <h3>代表投票</h3>
          <template v-if="context.status === 1 && context.role.groupId && myGroup">
            <div class="muted">当前账户所在小组内，一人一票投出代表。</div>
            <div>
              <div class="label">候选人地址</div>
              <select v-model="candidateAddress">
                <option value="">请选择候选人</option>
                <option v-for="member in myGroup.members" :key="member" :value="member">
                  {{ member }}
                </option>
              </select>
            </div>
            <button
              @click="submitVoteRepresentative"
              :disabled="!candidateAddress || detail.groupVoteSubmitted"
            >
              {{ detail.groupVoteSubmitted ? "当前账户已投票" : "提交代表投票" }}
            </button>
          </template>
          <div v-else class="muted">只有在锁组后，并且当前账户已经入组时，才能进行组内投票。</div>
        </div>

        <div v-if="pendingGroups.length && canManageContext" class="form-block stack">
          <h3>确认各组代表</h3>
          <div
            v-for="group in pendingGroups"
            :key="group.id"
            class="operation-list-item"
          >
            <div class="stack">
              <strong>小组 #{{ group.id }} - {{ group.name }}</strong>
              <span class="muted">成员 {{ group.memberCount }}，代表待确认</span>
            </div>
            <button
              class="ghost"
              @click="emit('finalize-group', { contextId: context.id, groupId: group.id })"
            >
              确认代表
            </button>
          </div>
        </div>

        <div v-if="context.status === 3 && canManageContext" class="form-block stack">
          <h3>发起下一层事项</h3>
          <div class="muted">上一层代表会自动成为下一层事项的参与者。</div>
          <div class="operation-hint-card">
            <strong>当前链路规则</strong>
            <span class="muted">
              当代表人数小于等于 {{ context.finalRepresentativeTarget }} 时，不再允许继续“代表选举”。
              当前已筛选出 {{ detail.representatives.length }} 位代表。
            </span>
          </div>
          <div>
            <div class="label">下一层事项名称</div>
            <input v-model="childName" placeholder="例如：班长候选层 / 社区提案表决层" />
          </div>
          <div>
            <div class="label">下一层事项描述</div>
            <textarea v-model="childDescription" placeholder="描述下一层事项的治理边界"></textarea>
          </div>
          <div>
            <div class="label">下一层事项类型</div>
            <select v-model="childType">
              <option value="0" :disabled="electionThresholdReached">继续代表选举</option>
              <option value="1">进入提案表决</option>
            </select>
          </div>
          <div v-if="electionThresholdReached && childType === '0'" class="muted">
            当前代表人数已经达到终止阈值，请改为“进入提案表决”，或者不再继续派生子事项。
          </div>
          <button
            @click="submitCreateChildContext"
            :disabled="!childName.trim() || !childDescription.trim() || (electionThresholdReached && childType === '0')"
          >
            由上一层代表生成下一层事项
          </button>
        </div>
      </template>

      <template v-else>
        <div class="form-block stack">
          <h3>提案创建</h3>
          <div v-if="!detail.proposal && context.role.isParticipant" class="stack">
            <div>
              <div class="label">提案标题</div>
              <input v-model="proposalTitle" placeholder="例如：更新社区安静时段规则" />
            </div>
            <div>
              <div class="label">提案说明</div>
              <textarea v-model="proposalDescription" placeholder="说明发起提案的原因和边界"></textarea>
            </div>
            <div>
              <div class="label">执行后的政策文本</div>
              <textarea v-model="proposalPolicyText" placeholder="提案通过后写入 GovernedBox 的文本"></textarea>
            </div>
            <button
              @click="submitProposal"
              :disabled="!proposalTitle.trim() || !proposalPolicyText.trim()"
            >
              创建提案
            </button>
          </div>
          <div v-else-if="!detail.proposal" class="muted">当前还没有提案，且当前账户不具备发起资格。</div>
          <div v-else class="muted">当前事项已经存在提案，下面可以继续投票或执行。</div>
        </div>

        <div v-if="detail.proposal" class="form-block stack">
          <h3>提案投票与执行</h3>
          <div class="inline">
            <span class="tag">提案 #{{ detail.proposal.id }}</span>
            <span class="tag" :class="detail.proposal.executed ? 'good' : 'warn'">
              {{ detail.proposal.executed ? "已执行" : "待执行" }}
            </span>
          </div>
          <div class="inline">
            <span class="tag good">赞成 {{ detail.proposal.yesVotes }}</span>
            <span class="tag danger">反对 {{ detail.proposal.noVotes }}</span>
          </div>

          <div v-if="context.role.isParticipant && !detail.proposal.executed" class="operation-button-row">
            <button
              @click="emit('vote-proposal', { contextId: context.id, proposalId: detail.proposal.id, support: true })"
              :disabled="detail.proposalVoteSubmitted"
            >
              {{ detail.proposalVoteSubmitted ? "已投票" : "赞成" }}
            </button>
            <button
              class="secondary"
              @click="emit('vote-proposal', { contextId: context.id, proposalId: detail.proposal.id, support: false })"
              :disabled="detail.proposalVoteSubmitted"
            >
              反对
            </button>
          </div>

          <button
            v-if="!detail.proposal.executed && (context.role.isParticipant || canManageContext)"
            class="ghost"
            @click="emit('execute-proposal', { contextId: context.id, proposalId: detail.proposal.id })"
          >
            执行提案并更新 GovernedBox
          </button>
        </div>
      </template>
    </div>
  </section>
</template>
