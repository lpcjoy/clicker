<script setup>
import { ref } from "vue";

defineProps({
  isOwner: {
    type: Boolean,
    default: false
  },
  connected: {
    type: Boolean,
    default: false
  }
});

const emit = defineEmits(["register-members", "create-root-context"]);

const memberAddresses = ref("");
const contextName = ref("");
const contextDescription = ref("");
const contextType = ref("0");
const finalRepresentativeTarget = ref("1");
const participantAddresses = ref("");

function submitMembers() {
  const addresses = memberAddresses.value
    .split(/[\s,]+/)
    .map((item) => item.trim())
    .filter(Boolean);

  emit("register-members", addresses);
}

function submitContext() {
  const participants = participantAddresses.value
    .split(/[\s,]+/)
    .map((item) => item.trim())
    .filter(Boolean);

  emit("create-root-context", {
    name: contextName.value.trim(),
    description: contextDescription.value.trim(),
    type: Number(contextType.value),
    finalRepresentativeTarget:
      Number(contextType.value) === 0 ? Number(finalRepresentativeTarget.value || 0) : 0,
    participants
  });
}
</script>

<template>
  <section class="card">
    <h2>管理员模块</h2>
    <p class="card-subtitle">管理员负责导入成员，以及创建最初的事项范围。</p>

    <div v-if="!connected" class="empty">请先连接钱包。</div>
    <div v-else-if="!isOwner" class="empty">当前连接账户不是管理员，仅可查看治理状态。</div>
    <div v-else class="two-column">
      <div class="form-block stack">
        <h3>成员注册</h3>
        <div>
          <div class="label">成员地址（逗号或换行分隔）</div>
          <textarea v-model="memberAddresses" placeholder="0x123..."></textarea>
        </div>
        <div class="muted">已注册成员会自动提示并跳过；重复地址会自动忽略。</div>
        <button @click="submitMembers" :disabled="!memberAddresses.trim()">批量添加成员</button>
      </div>

      <div class="form-block stack">
        <h3>事项创建</h3>
        <div>
          <div class="label">事项名称</div>
          <input v-model="contextName" placeholder="班级班长选举（第一层）" />
        </div>
        <div>
          <div class="label">事项描述</div>
          <textarea v-model="contextDescription" placeholder="描述当前治理事项的边界"></textarea>
        </div>
        <div>
          <div class="label">事项类型</div>
          <select v-model="contextType">
            <option value="0">代表选举</option>
            <option value="1">提案表决</option>
          </select>
        </div>
        <div v-if="contextType === '0'">
          <div class="label">终止代表人数</div>
          <input
            v-model="finalRepresentativeTarget"
            type="number"
            min="1"
            placeholder="1"
          />
          <div class="muted">当代表人数小于等于这个值时，不再允许继续创建“代表选举”子事项。</div>
        </div>
        <div>
          <div class="label">参与者地址（逗号或换行分隔）</div>
          <textarea v-model="participantAddresses" placeholder="只填入本事项有资格的人"></textarea>
        </div>
        <div class="muted">创建前会检查未注册参与者，并明确列出具体地址。</div>
        <button
          @click="submitContext"
          :disabled="!contextName.trim() || !participantAddresses.trim()"
        >
          创建根事项
        </button>
      </div>
    </div>
  </section>
</template>
