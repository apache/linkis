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

package org.apache.linkis.computation.client.once.simple;

import org.apache.linkis.common.conf.Configuration;
import org.apache.linkis.httpclient.dws.authentication.TokenAuthenticationStrategy;
import org.apache.linkis.httpclient.dws.config.DWSClientConfig;
import org.apache.linkis.httpclient.dws.config.DWSClientConfigBuilder;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;

class SimpleOnceJobBuilderTest {

  private static DWSClientConfig buildClientConfig(String tokenValue) {
    return ((DWSClientConfigBuilder)
            (DWSClientConfigBuilder.newBuilder()
                .addServerUrl("http://127.0.0.1:9001")
                .connectionTimeout(30000L)
                .discoveryEnabled(false)
                .loadbalancerEnabled(false)
                .maxConnectionSize(5)
                .retryEnabled(false)
                .readTimeout(30000L)
                .setAuthenticationStrategy(new TokenAuthenticationStrategy())
                .setAuthTokenKey("Validation-Code")
                .setAuthTokenValue(tokenValue)))
        .setDWSVersion("v1")
        .build();
  }

  @Test
  void testCreateBmlClientConfigReusesProvidedToken() {
    DWSClientConfig clientConfig = buildClientConfig("LINKIS-TEST-TOKEN");

    DWSClientConfig bmlClientConfig = SimpleOnceJobBuilder.createBmlClientConfig(clientConfig);

    assertEquals("LINKIS-TEST-TOKEN", bmlClientConfig.getAuthTokenValue());
    assertEquals("Token-Code", bmlClientConfig.getAuthTokenKey());
    assertEquals(clientConfig.getServerUrl(), bmlClientConfig.getServerUrl());
    assertNotNull(bmlClientConfig.getAuthenticationStrategy());
  }

  @Test
  void testCreateBmlClientConfigFallsBackToLinkisToken() {
    DWSClientConfig clientConfig = buildClientConfig("");

    DWSClientConfig bmlClientConfig = SimpleOnceJobBuilder.createBmlClientConfig(clientConfig);

    assertEquals(Configuration.LINKIS_TOKEN().getValue(), bmlClientConfig.getAuthTokenValue());
  }
}
