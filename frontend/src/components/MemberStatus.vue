<script setup>
defineProps({
  account: {
    type: String,
    default: ""
  },
  isRegistered: {
    type: Boolean,
    default: false
  },
  memberCount: {
    type: Number,
    default: 0
  },
  ownerAddress: {
    type: String,
    default: ""
  }
});
</script>

<template>
  <section class="card">
    <h2>成员状态</h2>
    <p class="card-subtitle">成员资格是全局准入；事项身份资格只在某个 context 内成立。</p>
    <div class="stack">
      <div class="inline">
        <span class="tag" :class="isRegistered ? 'good' : 'danger'">
          {{ isRegistered ? "已注册成员" : "未注册成员" }}
        </span>
        <span class="tag">{{ memberCount }} 个全局成员</span>
      </div>
      <div v-if="account" class="inline">
        <span class="tag" :class="account.toLowerCase() === ownerAddress.toLowerCase() ? 'warn' : ''">
          {{ account.toLowerCase() === ownerAddress.toLowerCase() ? "当前为管理员" : "当前不是管理员" }}
        </span>
      </div>
      <div>
        <div class="label">管理员地址</div>
        <div class="mono">{{ ownerAddress || "-" }}</div>
      </div>
    </div>
  </section>
</template>

