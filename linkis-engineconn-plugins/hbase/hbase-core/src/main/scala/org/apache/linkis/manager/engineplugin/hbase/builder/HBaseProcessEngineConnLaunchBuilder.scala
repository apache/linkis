/*
 * Licensed to the Apache Software Foundation (ASF) under one or more
 * contributor license agreements.  See the NOTICE file distributed with
 * this work for additional information regarding copyright ownership.
 * The ASF licenses this file to You under the Apache License, Version 2.0
 * (the "License"); you may not use this file except in compliance with
 * the License.  You may obtain a copy of the License at
 *
 *    http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package org.apache.linkis.manager.engineplugin.hbase.builder

import org.apache.linkis.manager.engineplugin.common.launch.entity.EngineConnBuildRequest
import org.apache.linkis.manager.engineplugin.common.launch.process.{
  JavaProcessEngineConnLaunchBuilder,
  LaunchConstants
}
import org.apache.linkis.manager.engineplugin.hbase.conf.HBaseConfiguration

import org.apache.commons.lang3.StringUtils

import java.util

class HBaseProcessEngineConnLaunchBuilder extends JavaProcessEngineConnLaunchBuilder {

  override protected def getEnvironment(implicit
      engineConnBuildRequest: EngineConnBuildRequest
  ): util.Map[String, String] = {
    val environment = super.getEnvironment(engineConnBuildRequest)
    val hbaseConfDir = HBaseConfiguration.HBASE_CONF_DIR.getValue
    if (StringUtils.isNotBlank(hbaseConfDir)) {
      LaunchConstants.addPathToClassPath(environment, hbaseConfDir)
    }
    environment
  }

}
