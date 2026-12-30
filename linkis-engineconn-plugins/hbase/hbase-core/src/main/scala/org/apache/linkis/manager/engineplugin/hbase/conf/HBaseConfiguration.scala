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

package org.apache.linkis.manager.engineplugin.hbase.conf

import org.apache.linkis.common.conf.CommonVars

object HBaseConfiguration {
  val HBASE_CONCURRENT_LIMIT = CommonVars[Int]("linkis.engineconn.hbase.concurrent.limit", 100)

  val HBASE_DEFAULT_KERBEOS_PRINCIPAL =
    CommonVars[String]("linkis.engineconn.hbase.default.kerberos.principal", "").getValue

  val HBASE_CONF_DIR = CommonVars[String](
    "linkis.engineconn.hbase.conf.dir",
    "",
    "hbase 配置目录(存放 hbase-site.xml 等)，默认空表示不注入，用于 hbase 引擎读取集群配置"
  )

}
