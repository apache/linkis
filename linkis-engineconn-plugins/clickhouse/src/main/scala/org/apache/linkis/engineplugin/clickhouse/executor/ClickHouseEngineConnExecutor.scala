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

import org.apache.linkis.common.log.LogUtils
import org.apache.linkis.common.utils.{OverloadUtils, Utils}
import org.apache.linkis.engineconn.computation.executor.entity.EngineConnTask
import org.apache.linkis.engineconn.computation.executor.execute.{
  ConcurrentComputationExecutor,
  EngineExecutionContext
}
import org.apache.linkis.engineconn.core.EngineConnObject
import org.apache.linkis.engineplugin.clickhouse.conf.ClickhouseConfiguration._
import org.apache.linkis.engineplugin.clickhouse.exception.ClickHouseClientException
import org.apache.linkis.governance.common.paser.SQLCodeParser
import org.apache.linkis.governance.common.utils.JobUtils
import org.apache.linkis.manager.common.entity.resource.{
  CommonNodeResource,
  LoadResource,
  NodeResource
}
import org.apache.linkis.manager.engineplugin.common.util.NodeResourceUtils
import org.apache.linkis.manager.label.entity.Label
import org.apache.linkis.manager.label.entity.engine.{EngineTypeLabel, UserCreatorLabel}
import org.apache.linkis.protocol.engine.JobProgressInfo
import org.apache.linkis.scheduler.executer.{
  AliasOutputExecuteResponse,
  ErrorExecuteResponse,
  ExecuteResponse,
  SuccessExecuteResponse
}
import org.apache.linkis.storage.domain.{Column, DataType}
import org.apache.linkis.storage.resultset.ResultSetFactory
import org.apache.linkis.storage.resultset.table.{TableMetaData, TableRecord}

import org.apache.commons.io.IOUtils
import org.apache.commons.lang3.StringUtils
import org.apache.commons.lang3.exception.ExceptionUtils

import org.springframework.util.CollectionUtils

import java.nio.charset.StandardCharsets
import java.sql.{Connection, DriverManager, ResultSet, Statement}
import java.util
import java.util.concurrent.ConcurrentHashMap

import scala.collection.mutable.ArrayBuffer

class ClickHouseEngineConnExecutor(override val outputPrintLimit: Int, val id: Int)
    extends ConcurrentComputationExecutor(outputPrintLimit) {

  private val executorLabels: util.List[Label[_]] = new util.ArrayList[Label[_]](2)

  private val connectionCache: util.Map[String, Connection] =
    new ConcurrentHashMap[String, Connection]()

  private val statementCache: util.Map[String, Statement] =
    new ConcurrentHashMap[String, Statement]()

  /** Overridable so tests can supply their own connection without a live ClickHouse server. */
  protected def openConnection(engineExecutorContext: EngineExecutionContext): Connection = {
    val configMap: util.Map[String, AnyRef] = engineExecutorContext.getOptions
    def option(key: String): String = {
      val v = configMap.get(key)
      if (v != null) String.valueOf(v) else null
    }
    def configOrOption(
        value: String,
        commonVars: org.apache.linkis.common.conf.CommonVars[String]
    ): String = {
      if (StringUtils.isNotBlank(value)) value else commonVars.getValue
    }
    val url = configOrOption(option(CLICKHOUSE_URL.key), CLICKHOUSE_URL)
    val user = configOrOption(option(CLICKHOUSE_USER.key), CLICKHOUSE_USER)
    val password = {
      val fromOptions = option(CLICKHOUSE_PASSWORD.key)
      if (StringUtils.isNotBlank(fromOptions)) fromOptions
      else {
        val fromConfig = CLICKHOUSE_PASSWORD.getValue
        if (StringUtils.isNotBlank(fromConfig)) fromConfig else null
      }
    }
    val database = configOrOption(option(CLICKHOUSE_DATABASE.key), CLICKHOUSE_DATABASE)

    val info = new util.Properties()
    info.setProperty("user", user)
    if (StringUtils.isNotBlank(password)) {
      info.setProperty("password", password)
    }
    // click_timeout and the socket timeouts ride the URL; keep them out of Properties.
    val suffix = new StringBuilder()
    suffix.append("connect_timeout=").append(CLICKHOUSE_CONNECT_TIMEOUT.getValue)
    val withTimeout = if (url.contains("?")) {
      url + "&" + suffix
    } else {
      url + "?" + suffix
    }
    val withDatabase = {
      if (
          StringUtils.isNotBlank(database) && !withTimeout.dropWhile(_ != '?').contains("database=")
      ) {
        withTimeout.replaceAll(
          "jdbc:clickhouse://([^/]+)/",
          "jdbc:clickhouse://$1/" + database + "/"
        )
      } else {
        withTimeout
      }
    }
    logger.info(s"clickhouse jdbc url: $withDatabase")
    DriverManager.getConnection(withDatabase, info)
  }

  override def init: Unit = {
    setCodeParser(new SQLCodeParser)
    super.init
  }

  private def getConnection(engineExecutorContext: EngineExecutionContext): Connection = {
    val taskId = engineExecutorContext.getJobId.get
    val cached = connectionCache.get(taskId)
    if (cached != null) {
      return cached
    }
    val connection = openConnection(engineExecutorContext)
    connectionCache.put(taskId, connection)
    connection
  }

  override def executeLine(
      engineExecutorContext: EngineExecutionContext,
      code: String
  ): ExecuteResponse = {
    val taskId = engineExecutorContext.getJobId.get
    var statement: Statement = null
    var resultSet: ResultSet = null
    try {
      val connection = getConnection(engineExecutorContext)
      statement = connection.createStatement()
      if (statement.getQueryTimeout == 0) {
        statement.setQueryTimeout(CLICKHOUSE_QUERY_TIMEOUT.getValue)
      }
      statement.setFetchSize(outputPrintLimit)
      statementCache.put(taskId, statement)
      val jobId = JobUtils.getJobIdFromMap(engineExecutorContext.getProperties)
      val realCode = if (StringUtils.isBlank(code)) "SELECT 1" else code.trim
      logger.info(s"clickhouse client begins to run code:\n $realCode")
      val isResultSetAvailable = statement.execute(realCode)
      if (isResultSetAvailable) {
        resultSet = statement.getResultSet
        if (resultSet == null) {
          // execute reported a result set but none is available (empty DDL/edge paths)
          SuccessExecuteResponse()
        } else {
          getExecResultSetOutput(engineExecutorContext, statement, resultSet)
        }
      } else {
        val updateCount = statement.getUpdateCount
        logger.info(s"only return affect rows : $updateCount")
        engineExecutorContext.appendStdout(s"only return affect rows : $updateCount")
        SuccessExecuteResponse()
      }
    } catch {
      case e: Throwable =>
        logger.error(s"Cannot run $code", e)
        val errorStr = ExceptionUtils.getStackTrace(e)
        engineExecutorContext.appendStdout(
          LogUtils.generateERROR(s"execute code failed!: $errorStr")
        )
        ErrorExecuteResponse(e.getMessage, e)
    } finally {
      if (resultSet != null) {
        Utils.tryAndWarn(resultSet.close())
      }
      if (statement != null) {
        Utils.tryAndWarn(statement.close())
      }
      statementCache.remove(taskId)
    }
  }

  override def execute(engineConnTask: EngineConnTask): ExecuteResponse = {
    val executeResponse = super.execute(engineConnTask)
    if (StringUtils.isNotBlank(engineConnTask.getTaskId)) {
      val taskId = engineConnTask.getTaskId
      val connection = connectionCache.remove(taskId)
      Utils.tryAndWarn(connection.close())
    }
    executeResponse
  }

  override def executeCompletely(
      engineExecutorContext: EngineExecutionContext,
      code: String,
      completedLine: String
  ): ExecuteResponse = null

  private def getExecResultSetOutput(
      engineExecutorContext: EngineExecutionContext,
      statement: Statement,
      resultSet: ResultSet
  ): ExecuteResponse = {
    val resultSetWriter =
      engineExecutorContext.createResultSetWriter(ResultSetFactory.TABLE_TYPE)
    Utils.tryFinally {
      if (isDDLCommand(statement.getUpdateCount, resultSet.getMetaData.getColumnCount)) {
        logger.info("current result is a ResultSet Object , but there are no more results!")
        SuccessExecuteResponse()
      } else {
        val md = resultSet.getMetaData
        val metaArrayBuffer = new ArrayBuffer[(String, String)]()
        for (i <- 1 to md.getColumnCount) {
          metaArrayBuffer.append(Tuple2(md.getColumnName(i), typeStr(md.getColumnType(i))))
        }
        val columns =
          metaArrayBuffer
            .map { c => new Column(c._1, DataType.toDataType(c._2), "") }
            .toArray[Column]
        val metaData = new TableMetaData(columns)
        resultSetWriter.addMetaData(metaData)
        Utils.tryCatch({
          while (resultSet.next()) {
            val r: Array[Any] = columns.indices.map { i =>
              resultSet.getObject(i + 1) match {
                case value: Array[Byte] => new String(value, StandardCharsets.UTF_8)
                case value: java.sql.Timestamp => value.toString
                case value: java.sql.Time => value.toString
                case value: java.sql.Date => value.toString
                case null => null
                case value => resultSet.getString(i + 1)
              }
            }.toArray
            resultSetWriter.addRecord(new TableRecord(r.asInstanceOf[Array[Any]]))
          }
        }) { case e: Exception =>
          return ErrorExecuteResponse("query clickhouse failed: " + e.getMessage, e)
        }
        val output = if (resultSetWriter != null) resultSetWriter.toString else null
        logger.info("sql executed completed.")
        AliasOutputExecuteResponse(null, output)
      }
    } {
      Utils.tryQuietly {
        IOUtils.closeQuietly(resultSetWriter)
      }
    }
  }

  protected def typeStr(dataType: Int): String = dataType match {
    case java.sql.Types.CHAR | java.sql.Types.VARCHAR | java.sql.Types.LONGVARCHAR => "string"
    case java.sql.Types.TINYINT | java.sql.Types.SMALLINT => "int"
    case java.sql.Types.INTEGER => "int"
    case java.sql.Types.BIGINT => "bigint"
    case java.sql.Types.FLOAT | java.sql.Types.REAL => "float"
    case java.sql.Types.DOUBLE => "double"
    case java.sql.Types.DECIMAL | java.sql.Types.NUMERIC => "decimal"
    case java.sql.Types.BOOLEAN | java.sql.Types.BIT => "boolean"
    case java.sql.Types.DATE => "date"
    case java.sql.Types.TIME => "time"
    case java.sql.Types.TIMESTAMP => "timestamp"
    case _ => "string"
  }

  protected def isDDLCommand(updatedCount: Int, columnCount: Int): Boolean = {
    updatedCount < 0 && columnCount <= 0
  }

  override def progress(taskID: String): Float = 0

  override def getProgressInfo(taskID: String): Array[JobProgressInfo] = {
    Array.empty[JobProgressInfo]
  }

  override def killTask(taskId: String): Unit = {
    val statement = statementCache.remove(taskId)
    if (null != statement) {
      Utils.tryAndWarn(statement.cancel())
    }
    val connection = connectionCache.remove(taskId)
    if (null != connection) {
      Utils.tryAndWarn(connection.close())
    }
    super.killTask(taskId)
  }

  override def getExecutorLabels(): util.List[Label[_]] = executorLabels

  override def setExecutorLabels(labels: util.List[Label[_]]): Unit = {
    if (!CollectionUtils.isEmpty(labels)) {
      executorLabels.clear()
      executorLabels.addAll(labels)
    }
  }

  override def supportCallBackLogs(): Boolean = false

  override def requestExpectedResource(expectedResource: NodeResource): NodeResource = {
    null
  }

  override def getCurrentNodeResource(): NodeResource = {
    NodeResourceUtils.appendMemoryUnitIfMissing(
      EngineConnObject.getEngineCreationContext.getOptions
    )

    val resource = new CommonNodeResource
    val usedResource = new LoadResource(OverloadUtils.getProcessMaxMemory, 1)
    resource.setUsedResource(usedResource)
    resource
  }

}
