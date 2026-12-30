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

package org.apache.linkis.server.security

import org.junit.jupiter.api.{Assertions, DisplayName, Test}

class SSOUtilsTest {

  @Test
  @DisplayName("constTest")
  def constTest(): Unit = {

    val sslEnable = SSOUtils.sslEnable
    Assertions.assertFalse(sslEnable)

  }

  @Test
  @DisplayName("getUserTicketIdMapTest")
  def getUserTicketIdMapTest(): Unit = {

    val ticketIdMap = SSOUtils.getUserTicketIdMap
    Assertions.assertNotNull(ticketIdMap)

  }

  @Test
  @DisplayName("decryptLoginTest")
  def decryptLoginTest(): Unit = {

    val decryptPwd = SSOUtils.decryptLogin("hadoop")
    Assertions.assertNotNull(decryptPwd)
  }

  @Test
  @DisplayName("requireSessionMapInFallbackDefaultTest")
  def requireSessionMapInFallbackDefaultTest(): Unit = {
    // The ignore-timeout fallback must validate the server-side session map by default, which
    // prevents logout ticket replay and forged tickets(ignore-timeout 回退默认必须校验服务端会话表，防止登出票据重放与伪造票据)
    val field = SSOUtils.getClass.getDeclaredFields
      .find(_.getName.contains("requireSessionMapInFallback"))
      .getOrElse(throw new IllegalStateException("requireSessionMapInFallback not found"))
    field.setAccessible(true)
    Assertions.assertTrue(field.get(SSOUtils).asInstanceOf[java.lang.Boolean].booleanValue())
  }

}
