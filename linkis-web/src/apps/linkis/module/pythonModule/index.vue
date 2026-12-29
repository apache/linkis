<!--
  ~ Licensed to the Apache Software Foundation (ASF) under one or more
  ~ contributor license agreements.  See the NOTICE file distributed with
  ~ this work for additional information regarding copyright ownership.
  ~ The ASF licenses this file to You under the Apache License, Version 2.0
  ~ (the "License"); you may not use this file except in compliance with
  ~ the License.  You may obtain a copy of the License at
  ~
  ~   http://www.apache.org/licenses/LICENSE-2.0
  ~
  ~ Unless required by applicable law or agreed to in writing, software
  ~ distributed under the License is distributed on an "AS IS" BASIS,
  ~ WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
  ~ See the License for the specific language governing permissions and
  ~ limitations under the License.
  -->

<template>
  <div class="python-module-wrapper" style="width: 100%; height: 100%">
    <div
      v-if="loadFailed"
      class="python-module-error"
      style="padding: 48px; text-align: center; color: #909399"
    >
      <p style="font-size: 16px; margin: 0 0 12px">Python 模块子应用加载失败</p>
      <p style="font-size: 13px; margin: 0">
        请确认 Python 模块已构建并部署到 dist/ 目录；若不使用该功能，可在 .env 中关闭
        VUE_APP_ENABLE_PYTHON_MODULE。
      </p>
    </div>
    <iframe
      v-else
      :src="target"
      frameborder="0"
      height="95%"
      width="100%"
      @error="onError"
    ></iframe>
  </div>
</template>
<script>
export default {
  name: 'pythonModule',
  data() {
    return {
      target: `./dist/?nocache=${new Date().getTime()}/#/index`,
      loadFailed: false,
    }
  },
  async mounted() {
    // A cross-origin iframe does not trigger onerror, so a same-origin HEAD request is used first
    // to probe whether the sub-application is deployed, avoiding a blank page without any hint when
    // the sub-application is missing(iframe 跨域时 onerror 不会触发，先用同源 HEAD 请求探测子应用是否已部署，避免子应用缺失时整页纯白、无任何提示。)
    try {
      const res = await fetch('./dist/index.html', { method: 'HEAD' })
      if (!res.ok) throw new Error('HTTP ' + res.status)
    } catch (e) {
      this.loadFailed = true
    }
  },
  methods: {
    onError() {
      this.loadFailed = true
    },
  },
}
</script>
