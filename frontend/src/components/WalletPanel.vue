<script setup>
defineProps({
  account: {
    type: String,
    default: ""
  },
  chainId: {
    type: Number,
    default: 0
  },
  networkName: {
    type: String,
    default: ""
  }
});

const emit = defineEmits(["connect"]);
</script>

<template>
  <section class="card">
    <h2>钱包连接</h2>
    <p class="card-subtitle">连接 MetaMask 后即可查看成员资格、事项身份和治理操作。</p>
    <div class="stack">
      <button @click="emit('connect')">{{ account ? "重新连接钱包" : "连接钱包" }}</button>
      <div v-if="account" class="stack">
        <span class="tag good">已连接</span>
        <div>
          <div class="label">当前账户</div>
          <div class="mono">{{ account }}</div>
        </div>
        <div class="inline">
          <span class="tag">网络：{{ networkName || "unknown" }}</span>
          <span class="tag">Chain ID：{{ chainId || "-" }}</span>
        </div>
      </div>
    </div>
  </section>
</template>

