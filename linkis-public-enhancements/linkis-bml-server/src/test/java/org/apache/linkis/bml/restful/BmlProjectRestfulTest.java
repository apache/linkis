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

package org.apache.linkis.bml.restful;

import org.apache.linkis.bml.common.BmlPermissionDeniedException;
import org.apache.linkis.bml.common.BmlProjectNoEditException;
import org.apache.linkis.bml.service.BmlProjectService;
import org.apache.linkis.bml.service.ResourceService;
import org.apache.linkis.server.utils.ModuleUserUtils;

import javax.servlet.http.HttpServletRequest;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.JsonNodeFactory;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.MockedStatic;
import org.mockito.Mockito;
import org.mockito.junit.jupiter.MockitoExtension;

/**
 * Authentication tests for the attach entry of BmlProjectRestful(BmlProjectRestful attach 入口鉴权测试)
 */
@ExtendWith(MockitoExtension.class)
public class BmlProjectRestfulTest {

  @InjectMocks private BmlProjectRestful bmlProjectRestful;

  @Mock private BmlProjectService bmlProjectService;

  @Mock private ResourceService resourceService;

  @Mock private HttpServletRequest request;

  private MockedStatic<ModuleUserUtils> moduleUserUtils;

  @BeforeEach
  public void setUp() {
    moduleUserUtils = Mockito.mockStatic(ModuleUserUtils.class);
    moduleUserUtils
        .when(
            () ->
                ModuleUserUtils.getOperationUser(
                    Mockito.any(HttpServletRequest.class), Mockito.anyString()))
        .thenReturn("mallory");
  }

  @AfterEach
  public void tearDown() {
    moduleUserUtils.close();
  }

  private JsonNode attachBody(String projectName, String resourceId) {
    ObjectNode node = JsonNodeFactory.instance.objectNode();
    node.put("projectName", projectName);
    node.put("resourceId", resourceId);
    return node;
  }

  @Test
  @DisplayName("attachResourceAndProject_rejectsResourceOfAnotherUser")
  public void attachResourceOfAnotherUserIsRejected() throws Exception {
    Mockito.when(bmlProjectService.isProjectOwner("p1", "mallory")).thenReturn(true);
    Mockito.when(resourceService.checkAuthority("mallory", "r1")).thenReturn(false);
    Assertions.assertThrows(
        BmlPermissionDeniedException.class,
        () -> bmlProjectRestful.attachResourceAndProject(request, attachBody("p1", "r1")));
    Mockito.verify(bmlProjectService, Mockito.never())
        .attach(Mockito.anyString(), Mockito.anyString(), Mockito.anyString());
  }

  @Test
  @DisplayName("attachResourceAndProject_allowsResourceOwner")
  public void attachResourceOwnerIsAllowed() throws Exception {
    Mockito.when(bmlProjectService.isProjectOwner("p1", "mallory")).thenReturn(true);
    Mockito.when(resourceService.checkAuthority("mallory", "r1")).thenReturn(true);
    bmlProjectRestful.attachResourceAndProject(request, attachBody("p1", "r1"));
    Mockito.verify(bmlProjectService).attach("mallory", "p1", "r1");
  }

  @Test
  @DisplayName("attachResourceAndProject_rejectsNonProjectOwner")
  public void attachByNonProjectOwnerIsRejected() throws Exception {
    Mockito.when(bmlProjectService.isProjectOwner("p1", "mallory")).thenReturn(false);
    Assertions.assertThrows(
        BmlProjectNoEditException.class,
        () -> bmlProjectRestful.attachResourceAndProject(request, attachBody("p1", "r1")));
    Mockito.verify(resourceService, Mockito.never())
        .checkAuthority(Mockito.anyString(), Mockito.anyString());
    Mockito.verify(bmlProjectService, Mockito.never())
        .attach(Mockito.anyString(), Mockito.anyString(), Mockito.anyString());
  }
}
