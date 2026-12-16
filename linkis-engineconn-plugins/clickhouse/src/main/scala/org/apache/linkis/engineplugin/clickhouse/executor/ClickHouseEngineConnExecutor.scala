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
import org.apache.linkis.engineconn.common.conf.EngineConnConf
import org.apache.linkis.engineconn.common.engineconn.EngineConn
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
    val configMap: util.Map[String, AnyRef] = engineExecutorContext.getOptions
    def option(key: String): String = {
      val v = configMap.get(key)
      if (v != null) String.valueOf(v) else null
    }
    val url = {
      val configured =
        StringUtils.defaultIfBlank(option("linkis.clickhouse.url"), CLICKHOUSE_URL.getValue)
      StringUtils.defaultIfBlank(configured, CLICKHOUSE_URL.getValue)
    }
    val user =
      StringUtils.defaultIfBlank(option("linkis.clickhouse.username"), CLICKHOUSE_USER.getValue)
    val password = option("linkis.clickhouse.password")
    val database =
      StringUtils.defaultIfBlank(option("linkis.clickhouse.database"), CLICKHOUSE_DATABASE.getValue)
    val builder = new StringBuilder(url)
    if (!url.contains("user=")) {
      builder.append(if (url.contains("?")) "&" else "?").append("user=").append(user)
    }
    if (StringUtils.isNotBlank(password) && !url.contains("password=")) {
      builder.append("&password=").append(password)
    }
    if (!url.contains("database=") && StringUtils.isNotBlank(database)) {
      builder.append("&database=").append(database)
    }
    val connection = DriverManager.getConnection(builder.toString)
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
    Utils.tryFinally {
      val connection = getConnection(engineExecutorContext)
      try {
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
          getExecResultSetOutput(engineExecutorContext, statement, resultSet)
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
      }
    } {
      connectionCache.remove(taskId)
      Utils.tryAndWarn {
        val c = connectionCache.get(taskId)
        if (c != null) c.close()
      }
    }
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
        metaArrayBuffer.map { c => new Column(c._1, DataType.toDataType(c._2), "") }.toArray[Column]
      val metaData = new TableMetaData(columns)
      val resultSetWriter =
        engineExecutorContext.createResultSetWriter(ResultSetFactory.TABLE_TYPE)
      resultSetWriter.addMetaData(metaData)
      Utils.tryCatch({
        while (resultSet.next()) {
          val r: Array[Any] = columns.indices.map { i =>
            resultSet.getObject(i + 1) match {
              case value: Array[Byte] => new String(value)
              case value: java.sql.Timestamp => value.toString
              case value: java.sql.Time => value.toString
              case value: java.sql.Date => value.toString
              case value: Any => resultSet.getString(i + 1)
              case _ => null
            }
          }.toArray
          resultSetWriter.addRecord(new TableRecord(r.asInstanceOf[Array[Any]]))
        }
      }) { case e: Exception =>
        return ErrorExecuteResponse("query clickhouse failed", e)
      }
      val output = if (resultSetWriter != null) resultSetWriter.toString else null
      Utils.tryQuietly {
        IOUtils.closeQuietly(resultSetWriter)
      }
      logger.info("sql executed completed.")
      AliasOutputExecuteResponse(null, output)
    }
  }

  private def typeStr(dataType: Int): String = dataType match {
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

  private def isDDLCommand(updatedCount: Int, columnCount: Int): Boolean = {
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
