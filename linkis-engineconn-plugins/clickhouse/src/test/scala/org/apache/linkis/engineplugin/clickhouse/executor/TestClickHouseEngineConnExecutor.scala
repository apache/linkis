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

package org.apache.linkis.engineplugin.clickhouse.executor

import org.apache.linkis.engineplugin.clickhouse.utils.ClickHouseCode

import org.junit.jupiter.api.Assertions
import org.junit.jupiter.api.Test

class TestClickHouseEngineConnExecutor {

  private val executor = new ClickHouseEngineConnExecutor(5000, 1)

  @Test
  def testTypeStrMapping: Unit = {
    Assertions.assertEquals("string", executor.typeStr(java.sql.Types.VARCHAR))
    Assertions.assertEquals("int", executor.typeStr(java.sql.Types.INTEGER))
    Assertions.assertEquals("bigint", executor.typeStr(java.sql.Types.BIGINT))
    Assertions.assertEquals("double", executor.typeStr(java.sql.Types.DOUBLE))
    Assertions.assertEquals("timestamp", executor.typeStr(java.sql.Types.TIMESTAMP))
    Assertions.assertEquals("string", executor.typeStr(java.sql.Types.OTHER))
  }

  @Test
  def testIsDDLCommand: Unit = {
    Assertions.assertTrue(executor.isDDLCommand(-1, 0))
    Assertions.assertFalse(executor.isDDLCommand(1, 0))
    Assertions.assertFalse(executor.isDDLCommand(-1, 3))
  }

  @Test
  def testCheckCodeRejectsEmpty: Unit = {
    Assertions.assertThrows(
      classOf[org.apache.linkis.engineplugin.clickhouse.exception.ClickHouseClientException],
      () => ClickHouseCode.checkCode("   ")
    )
  }

}
