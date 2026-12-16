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

package org.apache.linkis.engineplugin.clickhouse.conf

import org.apache.linkis.common.conf.CommonVars
import org.apache.linkis.storage.utils.StorageConfiguration

object ClickhouseConfiguration {

  val ENGINE_CONCURRENT_LIMIT = CommonVars[Int]("linkis.engineconn.concurrent.limit", 100)

  val DEFAULT_LIMIT = CommonVars[Int]("linkis.clickhouse.default.limit", 5000)

  val CLICKHOUSE_URL =
    CommonVars[String]("linkis.clickhouse.url", "jdbc:clickhouse://127.0.0.1:8123/default")

  val CLICKHOUSE_USER = CommonVars[String]("linkis.clickhouse.username", "default")

  val CLICKHOUSE_PASSWORD = CommonVars[String]("linkis.clickhouse.password", null)

  val CLICKHOUSE_DATABASE = CommonVars[String]("linkis.clickhouse.database", "default")

  val CLICKHOUSE_CONNECT_TIMEOUT =
    CommonVars[java.lang.Long]("linkis.clickhouse.connectTimeout.seconds", new lang.Long(60))

  val CLICKHOUSE_QUERY_TIMEOUT =
    CommonVars[java.lang.Integer]("linkis.clickhouse.queryTimeout.seconds", new lang.Integer(600))

  val CLICKHOUSE_USER_ISOLATION_MODE =
    CommonVars[Boolean]("linkis.clickhouse.user.isolation.mode", false)

  val CLICKHOUSE_DEFAULT_USER =
    CommonVars("linkis.clickhouse.default.start.user", StorageConfiguration.HDFS_ROOT_USER.getValue)

}
