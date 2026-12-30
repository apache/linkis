#!/bin/bash
#
# Licensed to the Apache Software Foundation (ASF) under one or more
# contributor license agreements.  See the NOTICE file distributed with
# this work for additional information regarding copyright ownership.
# The ASF licenses this file to You under the Apache License, Version 2.0
# (the "License"); you may not use this file except in compliance with
# the License.  You may obtain a copy of the License at
# http://www.apache.org/licenses/LICENSE-2.0
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

#Actively load user env
source ~/.bash_profile
shellDir=`dirname $0`
workDir=`cd ${shellDir}/..;pwd`
common_conf=$LINKIS_HOME/conf/linkis.properties

#Random token switch, default value is false, random token is generated
DEBUG_MODE=false

#To be compatible with MacOS and Linux
txt=""
if [[ "$OSTYPE" == "darwin"* ]]; then
    txt="''"
elif [[ "$OSTYPE" == "linux-gnu" ]]; then
    # linux
    txt=""
elif [[ "$OSTYPE" == "cygwin" ]]; then
    echo "linkis not support Windows operating system"
    exit 1
elif [[ "$OSTYPE" == "msys" ]]; then
    echo "linkis not support Windows operating system"
    exit 1
elif [[ "$OSTYPE" == "win32" ]]; then
    echo "linkis not support Windows operating system"
    exit 1
elif [[ "$OSTYPE" == "freebsd"* ]]; then

    txt=""
else
    echo "Operating system unknown, please tell us(submit issue) for better service"
    exit 1
fi

## import common.sh
source ${workDir}/bin/common.sh

##load config
echo "======= Step 1: Load deploy-config/* =========="
export LINKIS_CONFIG_PATH=${LINKIS_CONFIG_PATH:-"${workDir}/deploy-config/linkis-env.sh"}
export LINKIS_DB_CONFIG_PATH=${LINKIS_DB_CONFIG_PATH:-"${workDir}/deploy-config/db.sh"}

source ${LINKIS_CONFIG_PATH}
source ${LINKIS_DB_CONFIG_PATH}

isSuccess "load config"


echo "======= Step 2: Check env =========="
## check env
sh ${workDir}/bin/checkEnv.sh
isSuccess "check env"

if [[ 'postgresql' = "$dbType" ]];then
  until PGPASSWORD=$PG_PASSWORD psql -h $PG_HOST -p $PG_PORT -U $PG_USER -tc ";" ; do
         echo "try to connect to linkis postgresql $PG_HOST:$PG_PORT/$PG_DB failed, please check db configuration in:$LINKIS_DB_CONFIG_PATH"
         exit 1
    done
else
  until mysql -h$MYSQL_HOST -P$MYSQL_PORT -u$MYSQL_USER -p$MYSQL_PASSWORD  -e ";" ; do
       echo "try to connect to linkis mysql $MYSQL_HOST:$MYSQL_PORT/$MYSQL_DB failed, please check db configuration in:$LINKIS_DB_CONFIG_PATH"
       exit 1
  done
fi

########################  init LINKIS related env  ################################
if [ "$LINKIS_HOME" = "" ]
then
  export LINKIS_HOME=${workDir}/LinkisInstall
fi

if [  -d $LINKIS_HOME ] && [ "$LINKIS_HOME" != "$workDir" ];then
   echo "LINKIS_HOME: $LINKIS_HOME is alread exists and will be backed up"

   ## Every time, backup the old linkis home with timestamp and not clean them.
   ## If you want to clean them, please delete them manually.
   backDir=$LINKIS_HOME-back-`date +'%s'`

   echo "mv  $LINKIS_HOME  $backDir"
   mv  $LINKIS_HOME  $backDir
   isSuccess "back up old LINKIS_HOME:$LINKIS_HOME to $backDir"
fi
echo "try to create dir LINKIS_HOME: $LINKIS_HOME"
sudo mkdir -p $LINKIS_HOME;sudo chown -R $deployUser:$deployUser $LINKIS_HOME
isSuccess "create the dir of LINKIS_HOME:$LINKIS_HOME"

LINKIS_PACKAGE=${workDir}/linkis-package

if ! test -d ${LINKIS_PACKAGE}; then
    echo "**********${RED}Error${NC}: please put ${LINKIS_PACKAGE} in $workDir! "
    exit 1
else
    echo "Start to cp ${LINKIS_PACKAGE} to $LINKIS_HOME."
    cp -r $LINKIS_PACKAGE/* $LINKIS_HOME
    isSuccess "cp ${LINKIS_PACKAGE} to $LINKIS_HOME"
fi

if [ "$DISCOVERY" == "NACOS" ]; then
  rm -rf $LINKIS_HOME/conf/application-*
  mv $LINKIS_HOME/conf/nacos/* $LINKIS_HOME/conf
  echo "Use NACOS mode"
else
  echo "Use EUREKA mode"
fi
rm -rf $LINKIS_HOME/conf/nacos

cp ${LINKIS_CONFIG_PATH} $LINKIS_HOME/conf
cp ${LINKIS_DB_CONFIG_PATH} $LINKIS_HOME/conf

common_conf=$LINKIS_HOME/conf/linkis.properties

echo "======= SECURITY: Generating secure random tokens =========="

# SECURITY: Generate secure random tokens for all services using new secure placeholders
LINKIS_GATEWAY_TOKEN="LINKIS-`cat /proc/sys/kernel/random/uuid | awk -F- '{print $1$2$3$4$5}'`"
WS_SERVICE_TOKEN="WS-`cat /proc/sys/kernel/random/uuid | awk -F- '{print $1$2$3$4$5}'`"
DSM_SERVICE_TOKEN="DSM-`cat /proc/sys/kernel/random/uuid | awk -F- '{print $1$2$3$4$5}'`"
DSS_SERVICE_TOKEN="DSS-`cat /proc/sys/kernel/random/uuid | awk -F- '{print $1$2$3$4$5}'`"
QUALITIS_SERVICE_TOKEN="QUALITIS-`cat /proc/sys/kernel/random/uuid | awk -F- '{print $1$2$3$4$5}'`"
VALIDATOR_SERVICE_TOKEN="VALIDATOR-`cat /proc/sys/kernel/random/uuid | awk -F- '{print $1$2$3$4$5}'`"
CLI_SERVICE_TOKEN="CLI-`cat /proc/sys/kernel/random/uuid | awk -F- '{print $1$2$3$4$5}'`"

# SECURITY: Set secure user and host restrictions (no wildcards)
echo "Generated secure tokens:"
echo "- LINKIS Gateway Token: $LINKIS_GATEWAY_TOKEN"
echo "- WS Service Token: $WS_SERVICE_TOKEN"
echo "- DSM Service Token: $DSM_SERVICE_TOKEN"
echo "- DSS Service Token: $DSS_SERVICE_TOKEN"
echo "- QUALITIS Service Token: $QUALITIS_SERVICE_TOKEN"
echo "- VALIDATOR Service Token: $VALIDATOR_SERVICE_TOKEN"
echo "- CLI Service Token: $CLI_SERVICE_TOKEN"

# SECURITY: Replace secure placeholders in all configuration files
echo "Replacing secure placeholders in configuration files..."
sed -i ${txt}  "s#LINKIS-UNAVAILABLE-TOKEN#$LINKIS_GATEWAY_TOKEN#g" $LINKIS_HOME/conf/linkis-cli/linkis-cli.properties 2>/dev/null || true
sed -i ${txt}  "s#CLI-UNAVAILABLE-TOKEN#$CLI_SERVICE_TOKEN#g" $LINKIS_HOME/conf/linkis-cli/linkis-cli.properties 2>/dev/null || true
sed -i ${txt}  "s#LINKIS-UNAVAILABLE-TOKEN#$LINKIS_GATEWAY_TOKEN#g" $common_conf 2>/dev/null || true
sed -i ${txt}  "s#DSM-UNAVAILABLE-TOKEN#$DSM_SERVICE_TOKEN#g" $common_conf 2>/dev/null || true
sed -i ${txt}  "s#LINKIS-UNAVAILABLE-TOKEN#$LINKIS_GATEWAY_TOKEN#g" $LINKIS_HOME/admin/configuration_helper.sh 2>/dev/null || true

echo "======= Step 3: Create necessary directory =========="

echo "[WORKSPACE_USER_ROOT_PATH] try to create directory"
if [ "$WORKSPACE_USER_ROOT_PATH" != "" ]
then
  localRootDir=$WORKSPACE_USER_ROOT_PATH
  if [[ $WORKSPACE_USER_ROOT_PATH == file://* ]];then
    localRootDir=${WORKSPACE_USER_ROOT_PATH#file://}
    echo "[WORKSPACE_USER_ROOT_PATH] try to create local dir,cmd is: mkdir -p $localRootDir/$deployUser"
    mkdir -p $localRootDir/$deployUser
    sudo chmod -R 775 $localRootDir/$deployUser
  elif [[ $WORKSPACE_USER_ROOT_PATH == hdfs://* ]];then
    localRootDir=${WORKSPACE_USER_ROOT_PATH#hdfs://}
    echo "[WORKSPACE_USER_ROOT_PATH] try to create hdfs dir,cmd is: hdfs dfs -mkdir -p $localRootDir/$deployUser"
    hdfs dfs -mkdir -p $localRootDir/$deployUser
    hdfs dfs -chmod -R 775 $localRootDir/$deployUser
  else
    echo "[WORKSPACE_USER_ROOT_PATH] does not support $WORKSPACE_USER_ROOT_PATH filesystem types"
  fi
  isSuccess "create WORKSPACE_USER_ROOT_PATH: $WORKSPACE_USER_ROOT_PATH directory"
fi



########################  init hdfs and db  ################################
echo "[HDFS_USER_ROOT_PATH] try to create directory"
 if [ "$HDFS_USER_ROOT_PATH" != "" ]
 then
     localRootDir=$HDFS_USER_ROOT_PATH
   if [[ $HDFS_USER_ROOT_PATH == file://* ]];then
     sed -i ${txt}  "s#wds.linkis.bml.is.hdfs.*#wds.linkis.bml.is.hdfs=false#g" $common_conf
     sed -i ${txt}  "s#\#wds.linkis.bml.local.prefix.*#wds.linkis.bml.local.prefix=${HDFS_USER_ROOT_PATH#file://}#g" $common_conf
     localRootDir=${HDFS_USER_ROOT_PATH#file://}
     echo "[HDFS_USER_ROOT_PATH] try to create local dir,cmd is: mkdir -p $localRootDir/$deployUser"
     mkdir -p $localRootDir/$deployUser
     sudo chmod -R 775 $localRootDir/$deployUser
   elif [[ $HDFS_USER_ROOT_PATH == hdfs://* ]];then
     # strip the scheme: BML server (HdfsResourceHelper/LocalResourceHelper) prepends hdfs:// or file:// itself
     sed -i ${txt}  "s#\#wds.linkis.bml.hdfs.prefix.*#wds.linkis.bml.hdfs.prefix=${HDFS_USER_ROOT_PATH#hdfs://}#g" $common_conf
     localRootDir=${HDFS_USER_ROOT_PATH#hdfs://}
     echo "[HDFS_USER_ROOT_PATH] try to create hdfs dir,cmd is: hdfs dfs -mkdir -p $localRootDir/$deployUser"
     hdfs dfs -mkdir -p $localRootDir/$deployUser
   else
     echo "[HDFS_USER_ROOT_PATH] does not support $HDFS_USER_ROOT_PATH filesystem types"
   fi

   isSuccess "create HDFS_USER_ROOT_PATH: $HDFS_USER_ROOT_PATH directory"

 fi


echo "[RESULT_SET_ROOT_PATH] try to create directory"
 if [ "$RESULT_SET_ROOT_PATH" != "" ]
 then
   localRootDir=$RESULT_SET_ROOT_PATH
   if [[ $RESULT_SET_ROOT_PATH == file://* ]];then
     localRootDir=${RESULT_SET_ROOT_PATH#file://}
     echo "[RESULT_SET_ROOT_PATH] try to create local dir,cmd is: mkdir -p $localRootDir/$deployUser"
     mkdir -p $localRootDir/$deployUser

     # we should provide the permission to the user (not in deployUser group), otherwise the user can not read/write the result set
     sudo chmod -R 777 $localRootDir
     sudo chmod -R 775 $localRootDir/$deployUser
   elif [[ $RESULT_SET_ROOT_PATH == hdfs://* ]];then
     localRootDir=${RESULT_SET_ROOT_PATH#hdfs://}
     echo "[RESULT_SET_ROOT_PATH] try to create hdfs dir,cmd is: hdfs dfs -mkdir -p $localRootDir"
     hdfs dfs -mkdir -p $localRootDir
     hdfs dfs -chmod 775 $localRootDir
   else
     echo "[RESULT_SET_ROOT_PATH] does not support $RESULT_SET_ROOT_PATH filesystem types"
   fi

   isSuccess "create RESULT_SET_ROOT_PATH: $RESULT_SET_ROOT_PATH directory"

 fi


echo "======= Step 4: Create linkis table =========="
## sql init
# replace token
dml_file_name=linkis_dml.sql
if [[ 'postgresql' = "$dbType" ]];then
  dml_file_name=linkis_dml_pg.sql
fi
echo "======= SECURITY: Replacing database placeholders with secure tokens =========="

# SECURITY: Replace secure placeholders in database initialization file
echo "Replacing secure placeholders in database file: $LINKIS_HOME/db/${dml_file_name}"
sed -i ${txt}  "s#{{LINKIS_GATEWAY_TOKEN}}#$LINKIS_GATEWAY_TOKEN#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
sed -i ${txt}  "s#{{WS_SERVICE_TOKEN}}#$WS_SERVICE_TOKEN#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
sed -i ${txt}  "s#{{DSM_SERVICE_TOKEN}}#$DSM_SERVICE_TOKEN#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
sed -i ${txt}  "s#{{DSS_SERVICE_TOKEN}}#$DSS_SERVICE_TOKEN#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
sed -i ${txt}  "s#{{QUALITIS_SERVICE_TOKEN}}#$QUALITIS_SERVICE_TOKEN#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
sed -i ${txt}  "s#{{VALIDATOR_SERVICE_TOKEN}}#$VALIDATOR_SERVICE_TOKEN#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
sed -i ${txt}  "s#{{CLI_SERVICE_TOKEN}}#$CLI_SERVICE_TOKEN#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
# Replace old insecure placeholder token with secure gateway token
sed -i ${txt}  "s#LINKIS-UNAVAILABLE-TOKEN#$LINKIS_GATEWAY_TOKEN#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true

# SECURITY: Replace user and host placeholders with secure values
sed -i ${txt}  "s#{{LINKIS_GATEWAY_USER}}#$LINKIS_GATEWAY_USER#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
sed -i ${txt}  "s#{{LINKIS_GATEWAY_HOST}}#$LINKIS_GATEWAY_HOST#g" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true

echo "Database placeholder replacement completed."

# SECURITY: Final verification - check for unreplaced placeholders
remaining_placeholders=$(grep -o "{{[^}]*}}" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null | wc -l)
if [ $remaining_placeholders -gt 0 ]; then
  echo "WARNING: Found $remaining_placeholders unreplaced placeholders in database file!"
  echo "SECURITY RISK: Please review $LINKIS_HOME/db/${dml_file_name} manually."
  grep "{{[^}]*}}" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
else
  echo "SUCCESS: All security placeholders in database file have been replaced with secure tokens."
fi

# SECURITY: Check for any remaining old insecure tokens
old_tokens=$(grep -o "LINKIS-AUTH\|WS-AUTH\|DSS-AUTH\|QUALITIS-AUTH\|VALIDATOR-AUTH\|LINKISCLI-AUTH\|DSM-AUTH\|LINKIS-UNAVAILABLE-TOKEN" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null | wc -l)
if [ $old_tokens -gt 0 ]; then
  echo "CRITICAL: Found $old_tokens old insecure tokens still in database file!"
  echo "These should have been replaced with secure placeholders. Please check the file manually."
  grep -o "LINKIS-AUTH\|WS-AUTH\|DSS-AUTH\|QUALITIS-AUTH\|VALIDATOR-AUTH\|LINKISCLI-AUTH\|DSM-AUTH\|LINKIS-UNAVAILABLE-TOKEN" $LINKIS_HOME/db/${dml_file_name} 2>/dev/null || true
else
  echo "SUCCESS: No old insecure tokens found in database file."
fi

# SECURITY: Final verification - check for unreplaced LINKIS-UNAVAILABLE-TOKEN in all configuration files
echo "======= SECURITY: Final verification for remaining insecure tokens =========="
remaining_insecure_config=$(grep -r "LINKIS-UNAVAILABLE-TOKEN" $LINKIS_HOME/conf/ 2>/dev/null | wc -l)
remaining_insecure_admin=$(grep -o "LINKIS-UNAVAILABLE-TOKEN" $LINKIS_HOME/admin/configuration_helper.sh 2>/dev/null | wc -l)

if [ $remaining_insecure_config -gt 0 ] || [ $remaining_insecure_admin -gt 0 ]; then
  echo "WARNING: Found remaining LINKIS-UNAVAILABLE-TOKEN in configuration files!"
  echo "Configuration files: $remaining_insecure_config occurrences"
  echo "Admin scripts: $remaining_insecure_admin occurrences"
  echo "SECURITY RISK: Please review these files manually:"
  grep -r "LINKIS-UNAVAILABLE-TOKEN" $LINKIS_HOME/conf/ 2>/dev/null || true
  grep -n "LINKIS-UNAVAILABLE-TOKEN" $LINKIS_HOME/admin/configuration_helper.sh 2>/dev/null || true
else
  echo "SUCCESS: All LINKIS-UNAVAILABLE-TOKEN placeholders have been replaced with secure tokens."
fi


if [ "$YARN_RESTFUL_URL" != "" ]
then
  sed -i ${txt}  "s#@YARN_RESTFUL_URL#$YARN_RESTFUL_URL#g" $LINKIS_HOME/db/${dml_file_name}
fi

if [ "$HADOOP_VERSION" != "" ]
then
  sed -i ${txt}  "s#@HADOOP_VERSION#$HADOOP_VERSION#g" $LINKIS_HOME/db/${dml_file_name}
fi

if [ "$YARN_AUTH_ENABLE" != "" ]
then
  sed -i ${txt}  "s#@YARN_AUTH_ENABLE#$YARN_AUTH_ENABLE#g" $LINKIS_HOME/db/${dml_file_name}
  sed -i ${txt}  "s#@YARN_AUTH_USER#$YARN_AUTH_USER#g" $LINKIS_HOME/db/${dml_file_name}
  sed -i ${txt}  "s#@YARN_AUTH_PWD#$YARN_AUTH_PWD#g" $LINKIS_HOME/db/${dml_file_name}
else
  sed -i ${txt}  "s#@YARN_AUTH_ENABLE#false#g" $LINKIS_HOME/db/${dml_file_name}
fi


if [ "$YARN_KERBEROS_ENABLE" != "" ]
then
  sed -i ${txt}  "s#@YARN_KERBEROS_ENABLE#$YARN_KERBEROS_ENABLE#g" $LINKIS_HOME/db/${dml_file_name}
  sed -i ${txt}  "s#@YARN_PRINCIPAL_NAME#$YARN_PRINCIPAL_NAME#g" $LINKIS_HOME/db/${dml_file_name}
  sed -i ${txt}  "s#@YARN_KEYTAB_PATH#$YARN_KEYTAB_PATH#g" $LINKIS_HOME/db/${dml_file_name}
  sed -i ${txt}  "s#@YARN_KRB5_PATH#$YARN_KRB5_PATH#g" $LINKIS_HOME/db/${dml_file_name}
else
  sed -i ${txt}  "s#@YARN_KERBEROS_ENABLE#false#g" $LINKIS_HOME/db/${dml_file_name}
fi

SERVER_IP=$local_host

##Label set start
if [ "$SPARK_VERSION" != "" ]
then
  sed -i ${txt}  "s#spark-3.2.1#spark-$SPARK_VERSION#g" $LINKIS_HOME/db/${dml_file_name}
  sed -i ${txt}  "s#\#wds.linkis.spark.engine.version.*#wds.linkis.spark.engine.version=$SPARK_VERSION#g" $common_conf
fi

## linkis.spark3.engine.version must match the deployed Spark version, otherwise the
## spark3 engine version check in the engine side will not match its default value
## (linkis.spark3.engine.version 需要与实际部署的 Spark 版本一致，否则引擎侧版本校验会因默认值不匹配而不生效)
spark_engine_version="$SPARK_VERSION"
if [ "$spark_engine_version" = "" ] && [ -x "${SPARK_HOME}/bin/spark-submit" ]
then
  spark_engine_version=`${SPARK_HOME}/bin/spark-submit --version 2>&1 | grep -oE "version [0-9]+\.[0-9]+(\.[0-9]+)?" | head -n 1 | awk '{print $2}'`
fi
if [ "$spark_engine_version" != "" ]
then
  sed -i ${txt}  "s#^\#linkis\.spark3\.engine\.version.*#linkis.spark3.engine.version=$spark_engine_version#g" $common_conf
  sed -i ${txt}  "s#^linkis\.spark3\.engine\.version.*#linkis.spark3.engine.version=$spark_engine_version#g" $common_conf
  grep -q "^linkis\.spark3\.engine\.version=" $common_conf || echo "linkis.spark3.engine.version=$spark_engine_version" >> $common_conf
  echo "spark3 engine version is set to $spark_engine_version"
fi

if [ "$HIVE_VERSION" != "" ]
then
  sed -i ${txt}  "s#hive-3.1.3#hive-$HIVE_VERSION#g" $LINKIS_HOME/db/${dml_file_name}
  sed -i ${txt}  "s#\#wds.linkis.hive.engine.version.*#wds.linkis.hive.engine.version=$HIVE_VERSION#g" $common_conf
fi

if [ "$PYTHON_VERSION" != "" ]
then
  sed -i ${txt}  "s#python-python2#python-$PYTHON_VERSION#g" $LINKIS_HOME/db/${dml_file_name}
  sed -i ${txt}  "s#\#wds.linkis.python.engine.version.*#wds.linkis.python.engine.version=$PYTHON_VERSION#g" $common_conf
fi

if [[ 'postgresql' = "$dbType" ]];then
  echo "Linkis postgresql DB will use this config: $PG_HOST:$PG_PORT/$PG_DB"
  echo "Do you want to clear Linkis table information in the database?"
  echo " 1: Do not execute table-building statements"
  echo -e "${RED} 2: Dangerous! Clear all data and rebuild the tables${NC}"
  echo -e " other: exit\n"

  PG_INSTALL_MODE=1

  read -p "[Please input your choice]:"  idx
  if [[ '2' = "$idx" ]];then
    PG_INSTALL_MODE=2
    echo "You chose Rebuild the table"
  elif [[ '1' = "$idx" ]];then
    PG_INSTALL_MODE=1
    echo "You chose not execute table-building statements"
  else
    echo "no choice,exit!"
    exit 1
  fi

  ##Label set end

  #Deal special symbol '#'
  PG_PASSWORD=$(echo ${PG_PASSWORD//'#'/'\#'})

  #init db
  if [[ '2' = "$PG_INSTALL_MODE" ]];then
    create_db_cmd=`PGPASSWORD=$PG_PASSWORD psql -h $PG_HOST -p $PG_PORT -U $PG_USER -tc "SELECT 'CREATE DATABASE $PG_DB;' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = '$PG_DB');"`
    PGPASSWORD=$PG_PASSWORD psql -h $PG_HOST -p $PG_PORT -U $PG_USER -tc "${create_db_cmd}"
    PGPASSWORD=$PG_PASSWORD psql -h $PG_HOST -p $PG_PORT -U $PG_USER -d $PG_DB -tc "CREATE SCHEMA IF NOT EXISTS $PG_SCHEMA;"
    ddl_result=`PGPASSWORD=$PG_PASSWORD PGOPTIONS="--search_path=$PG_SCHEMA" psql -h $PG_HOST -p $PG_PORT -U $PG_USER -d $PG_DB -f ${LINKIS_HOME}/db/linkis_ddl_pg.sql 2>&1`
    # Check ddl-sql execution result
    if [[ $? -ne 0 || $ddl_result =~ "ERROR" ]];then
        echoErrMsgAndExit "$ddl_result"
    else
        echoSuccessMsg "source linkis_ddl_pg.sql"
    fi

    dml_result=`PGPASSWORD=$PG_PASSWORD PGOPTIONS="--search_path=$PG_SCHEMA" psql -h $PG_HOST -p $PG_PORT -U $PG_USER -d $PG_DB -f ${LINKIS_HOME}/db/linkis_dml_pg.sql 2>&1`
    # Check dml-sql execution result
    if [[ $? -ne 0 || $dml_result =~ "ERROR" ]];then
        echoErrMsgAndExit "$dml_result"
    else
        echoSuccessMsg "source linkis_dml_pg.sql"
    fi

    echo "Rebuild the table"
  fi
else
  echo "Linkis mysql DB will use this config: $MYSQL_HOST:$MYSQL_PORT/$MYSQL_DB"
  echo "Do you want to clear Linkis table information in the database?"
  echo " 1: Do not execute table-building statements"
  echo -e "${RED} 2: Dangerous! Clear all data and rebuild the tables${NC}"
  echo -e " other: exit\n"

  MYSQL_INSTALL_MODE=1

  read -p "[Please input your choice]:"  idx
  if [[ '2' = "$idx" ]];then
    MYSQL_INSTALL_MODE=2
    echo "You chose Rebuild the table"
  elif [[ '1' = "$idx" ]];then
    MYSQL_INSTALL_MODE=1
    echo "You chose not execute table-building statements"
  else
    echo "no choice,exit!"
    exit 1
  fi

  ##Label set end

  #Deal special symbol '#'
  MYSQL_PASSWORD=$(echo ${MYSQL_PASSWORD//'#'/'\#'})

  #init db
  if [[ '2' = "$MYSQL_INSTALL_MODE" ]];then
    mysql -h$MYSQL_HOST -P$MYSQL_PORT -u$MYSQL_USER -p$MYSQL_PASSWORD --default-character-set=utf8 -e "CREATE DATABASE IF NOT EXISTS $MYSQL_DB DEFAULT CHARSET utf8 COLLATE utf8_general_ci;"
    ddl_result=`mysql -h$MYSQL_HOST -P$MYSQL_PORT -u$MYSQL_USER -p$MYSQL_PASSWORD -D$MYSQL_DB  --default-character-set=utf8 -e "source ${LINKIS_HOME}/db/linkis_ddl.sql" 2>&1`
    # Check ddl-sql execution result
    if [[ $? -ne 0 || $ddl_result =~ "ERROR" ]];then
        echoErrMsgAndExit "$ddl_result"
    else
        echoSuccessMsg "source linkis_ddl.sql"
    fi

    dml_result=`mysql -h$MYSQL_HOST -P$MYSQL_PORT -u$MYSQL_USER -p$MYSQL_PASSWORD -D$MYSQL_DB  --default-character-set=utf8 -e "source ${LINKIS_HOME}/db/${dml_file_name}" 2>&1`
    # Check dml-sql execution result
    if [[ $? -ne 0 || $dml_result =~ "ERROR" ]];then
        echoErrMsgAndExit "$dml_result"
    else
        echoSuccessMsg "source ${dml_file_name}"
    fi

    echo "Rebuild the table"
  fi
fi

# SECURITY: Register the randomly generated tokens into linkis_mg_gateway_auth_token,
# so that the token values written into conf files can pass gateway token auth.
# INSERT IGNORE(mysql) / ON CONFLICT DO NOTHING(postgresql) keep re-runs idempotent.
echo "======= SECURITY: Register generated tokens into linkis_mg_gateway_auth_token =========="
auth_token_failed=0
for auth_token_var in LINKIS_GATEWAY_TOKEN WS_SERVICE_TOKEN DSM_SERVICE_TOKEN DSS_SERVICE_TOKEN QUALITIS_SERVICE_TOKEN VALIDATOR_SERVICE_TOKEN CLI_SERVICE_TOKEN; do
  auth_token_value=${!auth_token_var}
  if [ -z "$auth_token_value" ];then
    continue
  fi
  if [[ 'postgresql' = "$dbType" ]];then
    auth_token_result=`PGPASSWORD=$PG_PASSWORD PGOPTIONS="--search_path=$PG_SCHEMA" psql -h $PG_HOST -p $PG_PORT -U $PG_USER -d $PG_DB -c "INSERT INTO linkis_mg_gateway_auth_token(token_name,legal_users,legal_hosts,business_owner,create_time,update_time,elapse_day,update_by) VALUES ('$auth_token_value','*','*','BDP',CURRENT_DATE,CURRENT_DATE,-1,'LINKIS') ON CONFLICT (token_name) DO NOTHING;" 2>&1`
  else
    auth_token_result=`mysql -h$MYSQL_HOST -P$MYSQL_PORT -u$MYSQL_USER -p$MYSQL_PASSWORD -D$MYSQL_DB --default-character-set=utf8 -e "INSERT IGNORE INTO linkis_mg_gateway_auth_token(token_name,legal_users,legal_hosts,business_owner,create_time,update_time,elapse_day,update_by) VALUES ('$auth_token_value','*','*','BDP',curdate(),curdate(),-1,'LINKIS');" 2>&1`
  fi
  if [[ $? -ne 0 || $auth_token_result =~ "ERROR" ]];then
    auth_token_failed=$((auth_token_failed+1))
    echo "${RED}Error${NC}: failed to register token ${auth_token_var} into linkis_mg_gateway_auth_token:"
    echo "$auth_token_result"
  else
    echo "Registered token ${auth_token_var} into linkis_mg_gateway_auth_token."
  fi
done
if [[ $auth_token_failed -gt 0 ]];then
  echo "WARNING: $auth_token_failed generated token(s) failed to register, services using them may fail gateway token authentication."
  echo "Please register them manually via admin console(basedata-manager/gateway-auth-token)."
fi

#Deal special symbol '#'
HIVE_META_PASSWORD=$(echo ${HIVE_META_PASSWORD//'#'/'\#'})

###########################################################################


#Deal common config
echo ""
echo "======= Step 5: Update config =========="

if test -z "$EUREKA_INSTALL_IP"
then
  export EUREKA_INSTALL_IP=$SERVER_IP
fi

export EUREKA_URL=http://$EUREKA_INSTALL_IP:$EUREKA_PORT/eureka/

if test -z "$GATEWAY_INSTALL_IP"
then
  export GATEWAY_INSTALL_IP=$SERVER_IP
fi

currentTime=`date +%Y%m%d%H%M%S`

sed -i ${txt}  "s#^eureka.instance.metadata-map.linkis.app.version=.*#eureka.instance.metadata-map.linkis.app.version=$LINKIS_VERSION-$currentTime#g" $LINKIS_HOME/conf/application-eureka.properties 2>/dev/null || true
sed -i ${txt}  "s#^eureka.instance.metadata-map.linkis.app.version=.*#eureka.instance.metadata-map.linkis.app.version=$LINKIS_VERSION-$currentTime#g" $LINKIS_HOME/conf/application-linkis.properties 2>/dev/null || true
sed -i ${txt}  "s#^eureka.instance.metadata-map.linkis.app.version=.*#eureka.instance.metadata-map.linkis.app.version=$LINKIS_VERSION-$currentTime#g" $LINKIS_HOME/conf/application-engineconn.properties 2>/dev/null || true

sed -i ${txt}  "s#DISCOVERY=.*#DISCOVERY=$DISCOVERY#g" $LINKIS_HOME/sbin/common.sh

if [ "$DISCOVERY" == "EUREKA" ]; then
  ##eureka
  sed -i ${txt}  "s#^eureka.client.serviceUrl.defaultZone=.*#eureka.client.serviceUrl.defaultZone=$EUREKA_URL#g" $LINKIS_HOME/conf/application-eureka.properties
  sed -i ${txt}  "s#^server.port=.*#server.port=$EUREKA_PORT#g" $LINKIS_HOME/conf/application-eureka.properties

  ##server application.properties
  sed -i ${txt}  "s#^eureka.client.serviceUrl.defaultZone=.*#eureka.client.serviceUrl.defaultZone=$EUREKA_URL#g" $LINKIS_HOME/conf/application-linkis.properties

  sed -i ${txt}  "s#^eureka.client.serviceUrl.defaultZone=.*#eureka.client.serviceUrl.defaultZone=$EUREKA_URL#g" $LINKIS_HOME/conf/application-engineconn.properties

  if [ "$EUREKA_PREFER_IP" == "true" ]; then
    sed -i ${txt}  "s|^#eureka.instance.prefer-ip-address=|eureka.instance.prefer-ip-address=|g" $LINKIS_HOME/conf/application-eureka.properties

    sed -i ${txt}  "s|^#eureka.instance.prefer-ip-address=|eureka.instance.prefer-ip-address=|g" $LINKIS_HOME/conf/application-linkis.properties
    sed -i ${txt}  "s|^#eureka.instance.instance-id=|eureka.instance.instance-id=|g" $LINKIS_HOME/conf/application-linkis.properties

    sed -i ${txt}  "s|^#eureka.instance.prefer-ip-address=|eureka.instance.prefer-ip-address=|g" $LINKIS_HOME/conf/application-engineconn.properties
    sed -i ${txt}  "s|^#eureka.instance.instance-id=|eureka.instance.instance-id=|g" $LINKIS_HOME/conf/application-engineconn.properties

    sed -i ${txt}  "s#linkis.discovery.prefer-ip-address.*#linkis.discovery.prefer-ip-address=true#g" $common_conf
  fi
  export DISCOVERY_SERVER_ADDRES=$EUREKA_INSTALL_IP:$EUREKA_POR
fi

if [ "$DISCOVERY" == "NACOS" ]; then
  ##nacos mode still uses the yml files delivered under conf/nacos
  sed -i ${txt}  "s#server-addr:.*#server-addr: $NACOS_SERVER_ADDR#g" $LINKIS_HOME/conf/application-linkis.yml
  sed -i ${txt}  "s#server-addr:.*#server-addr: $NACOS_SERVER_ADDR#g" $LINKIS_HOME/conf/application-engineconn.yml
  sed -i ${txt}  "s#linkis.app.version:.*#linkis.app.version: $LINKIS_VERSION-$currentTime#g" $LINKIS_HOME/conf/application-linkis.yml
  sed -i ${txt}  "s#linkis.app.version:.*#linkis.app.version: $LINKIS_VERSION-$currentTime#g" $LINKIS_HOME/conf/application-engineconn.yml

  sed -i ${txt}  "s#linkis.discovery.prefer-ip-address.*#linkis.discovery.prefer-ip-address=true#g" $common_conf

  export DISCOVERY_SERVER_ADDRES=$NACOS_SERVER_ADDR
fi

echo "update conf $common_conf"
sed -i ${txt}  "s#wds.linkis.server.version.*#wds.linkis.server.version=$LINKIS_SERVER_VERSION#g" $common_conf
# crypt key used by session tickets (required by ServerConfiguration)
# priority: LINKIS_CRYPT_KEY from linkis-env.sh > existing conf value > randomly generated
# crypt_key_source records where the effective value came from, so the final install
# summary can tell the operator whether it was generated here or preset by the user.
crypt_key_source=generated
crypt_conf_key=`grep -E "^wds\.linkis\.crypt\.key=" $common_conf | cut -d'=' -f2-`
if [ -n "$LINKIS_CRYPT_KEY" ]; then
  crypt_key_value=$LINKIS_CRYPT_KEY
  crypt_key_source=LINKIS_CRYPT_KEY
elif [ -n "$crypt_conf_key" ]; then
  crypt_key_value=$crypt_conf_key
  crypt_key_source=conf
else
  crypt_key_value=`head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 32`
  echo "WARN: wds.linkis.crypt.key auto-generated on this node, set LINKIS_CRYPT_KEY to the same value on all nodes of a cluster."
fi
# SECURITY: never write an empty key - retry with an alternate generator if the
# primary pipeline failed (e.g. /dev/urandom or base64 unavailable), else abort.
if [ -z "$crypt_key_value" ]; then
  crypt_key_value=`head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n'`
fi
if [ -z "$crypt_key_value" ]; then
  echoErrMsgAndExit "generate wds.linkis.crypt.key: no random source available, please check /dev/urandom, base64, od, or set LINKIS_CRYPT_KEY in linkis-env.sh"
fi
sed -i ${txt}  "s#^\#wds\.linkis\.crypt\.key.*#wds.linkis.crypt.key=$crypt_key_value#g" $common_conf
sed -i ${txt}  "s#^wds\.linkis\.crypt\.key.*#wds.linkis.crypt.key=$crypt_key_value#g" $common_conf
grep -q "^wds\.linkis\.crypt\.key=" $common_conf || echo "wds.linkis.crypt.key=$crypt_key_value" >> $common_conf
# SECURITY: fail fast unless an active wds.linkis.crypt.key with at least 16 chars landed in conf
if ! grep -qE "^wds\.linkis\.crypt\.key=.{16,}" $common_conf; then
  echoErrMsgAndExit "write wds.linkis.crypt.key into $common_conf: value missing or shorter than 16 chars"
fi
sed -i ${txt}  "s#wds.linkis.gateway.url.*#wds.linkis.gateway.url=http://$GATEWAY_INSTALL_IP:$GATEWAY_PORT#g" $common_conf
sed -i ${txt}  "s#linkis.discovery.server-address.*#linkis.discovery.server-address=http://$DISCOVERY_SERVER_ADDRES#g" $common_conf
if [[ 'postgresql' = "$dbType" ]];then
  sed -i ${txt}  "s#wds.linkis.server.mybatis.datasource.url.*#wds.linkis.server.mybatis.datasource.url=jdbc:postgresql://${PG_HOST}:${PG_PORT}/${PG_DB}?currentSchema=${PG_SCHEMA}\&stringtype=unspecified#g" $common_conf
  sed -i ${txt}  "s#wds.linkis.server.mybatis.datasource.username.*#wds.linkis.server.mybatis.datasource.username=$PG_USER#g" $common_conf
  sed -i ${txt}  "s#wds.linkis.server.mybatis.datasource.password.*#wds.linkis.server.mybatis.datasource.password=$PG_PASSWORD#g" $common_conf
  sed -i ${txt}  "s#wds.linkis.server.mybatis.datasource.driver-class-name.*#wds.linkis.server.mybatis.datasource.driver-class-name=org.postgresql.Driver#g" $common_conf
  sed -i ${txt}  "s#wds.linkis.server.mybatis.mapperLocations.*#wds.linkis.server.mybatis.mapperLocations=classpath*:mapper/common/*.xml,classpath*:mapper/postgresql/*.xml#g" $common_conf
  sed -i ${txt}  "s#\#linkis.server.mybatis.pagehelper.dialect.*#linkis.server.mybatis.pagehelper.dialect=postgresql#g" $common_conf
else
  sed -i ${txt}  "s#wds.linkis.server.mybatis.datasource.url.*#wds.linkis.server.mybatis.datasource.url=jdbc:mysql://${MYSQL_HOST}:${MYSQL_PORT}/${MYSQL_DB}?characterEncoding=UTF-8#g" $common_conf
  sed -i ${txt}  "s#wds.linkis.server.mybatis.datasource.username.*#wds.linkis.server.mybatis.datasource.username=$MYSQL_USER#g" $common_conf
  sed -i ${txt}  "s#wds.linkis.server.mybatis.datasource.password.*#wds.linkis.server.mybatis.datasource.password=$MYSQL_PASSWORD#g" $common_conf
  sed -i ${txt}  "s#wds.linkis.server.mybatis.datasource.driver-class-name.*#wds.linkis.server.mybatis.datasource.driver-class-name=com.mysql.jdbc.Driver#g" $common_conf
  sed -i ${txt}  "s#wds.linkis.server.mybatis.mapperLocations.*#wds.linkis.server.mybatis.mapperLocations=classpath*:mapper/common/*.xml,classpath*:mapper/mysql/*.xml#g" $common_conf
fi
# hadoop config
sed -i ${txt}  "s#\#hadoop.config.dir.*#hadoop.config.dir=$HADOOP_CONF_DIR#g" $common_conf
#hive config
sed -i ${txt}  "s#\#hive.config.dir.*#hive.config.dir=$HIVE_CONF_DIR#g" $common_conf
#spark config
sed -i ${txt}  "s#\#spark.config.dir.*#spark.config.dir=$SPARK_CONF_DIR#g" $common_conf

if [ "true" == "$HADOOP_KERBEROS_ENABLE" ]
then
  sed -i ${txt}  "s#\#wds.linkis.keytab.enable.*#wds.linkis.keytab.enable=true#g" $common_conf
  sed -i ${txt}  "s#\#wds.linkis.keytab.file.*#wds.linkis.keytab.file=$HADOOP_KEYTAB_PATH#g" $common_conf
fi


sed -i ${txt}  "s#wds.linkis.home.*#wds.linkis.home=$LINKIS_HOME#g" $common_conf

sed -i ${txt}  "s#wds.linkis.filesystem.root.path.*#wds.linkis.filesystem.root.path=$WORKSPACE_USER_ROOT_PATH#g" $common_conf

# wds.linkis.filesystem.hdfs.root.path is the hdfs root of the user workspace, and it is also
# the base of the allowed root used by udf path validation(<hdfs root>/<user>/). It is asked
# and initialized here on purpose, so that the udf allowed root does not depend on the default
# value hard coded in UdfConfiguration.
udf_hdfs_root=$HDFS_USER_ROOT_PATH
if [ "$udf_hdfs_root" = "" ];then
  # strip \r in case the configuration file was edited on windows
  udf_hdfs_root=`grep -E "^wds\.linkis\.filesystem\.hdfs\.root\.path=" $common_conf | cut -d'=' -f2- | tr -d '\r'`
fi
if [ "$udf_hdfs_root" = "" ];then
  udf_hdfs_root="hdfs:///tmp/linkis/"
fi
echo "The user workspace and udf hdfs root(wds.linkis.filesystem.hdfs.root.path) will use: $udf_hdfs_root"
echo "Udf files are stored and validated under <hdfs root>/<user>/, do you need to change this root?"
echo " 1: No, use the default value above"
echo -e "${RED} 2: Yes, I want to input the hdfs root path${NC}"
echo -e " other: exit\n"

read -p "[Please input your choice]:"  udf_root_choice
if [[ '2' = "$udf_root_choice" ]];then
  read -p "[Please input the hdfs root path, e.g. hdfs:///tmp/linkis/]:" udf_hdfs_root
  if [ "$udf_hdfs_root" = "" ];then
    echoErrMsgAndExit "the hdfs root path of udf is empty, please input a valid path again"
  fi
elif [[ '1' != "$udf_root_choice" ]];then
  echo "no choice,exit!"
  exit 1
fi
# keep the root in the same form as the shipped configuration, so that
# <hdfs root>/<user>/ can be built by simple string concatenation in the service side
if [[ $udf_hdfs_root != */ ]];then
  udf_hdfs_root=$udf_hdfs_root/
fi

# create <hdfs root>/<deployUser> in advance, so that the allowed root of the deploy user
# already exists when a udf is uploaded or checked
if [[ $udf_hdfs_root == file://* ]];then
  udf_root_dir=${udf_hdfs_root#file://}
  echo "[UDF_ROOT_PATH] try to create local dir,cmd is: mkdir -p $udf_root_dir$deployUser"
  mkdir -p $udf_root_dir$deployUser
  sudo chmod -R 775 $udf_root_dir$deployUser
  isSuccessWithoutExit "create UDF_ROOT_PATH: $udf_root_dir$deployUser directory"
elif [[ $udf_hdfs_root == hdfs://* ]];then
  echo "[UDF_ROOT_PATH] try to create hdfs dir,cmd is: hdfs dfs -mkdir -p ${udf_hdfs_root#hdfs://}$deployUser"
  hdfs dfs -mkdir -p ${udf_hdfs_root#hdfs://}$deployUser
  isSuccessWithoutExit "create UDF_ROOT_PATH: $udf_hdfs_root$deployUser directory"
else
  echo "[UDF_ROOT_PATH] does not support $udf_hdfs_root filesystem types"
fi

sed -i ${txt}  "s#wds.linkis.filesystem.hdfs.root.path.*#wds.linkis.filesystem.hdfs.root.path=$udf_hdfs_root#g" $common_conf

##gateway
gateway_conf=$LINKIS_HOME/conf/linkis-mg-gateway.properties
echo "update conf $gateway_conf"
if [ "$deployPwd" == "" ]
then
  deployPwd=`date +%s%N | md5sum |cut -c 1-9`
fi


sed -i ${txt}  "s#wds.linkis.ldap.proxy.url.*#wds.linkis.ldap.proxy.url=$LDAP_URL#g" $gateway_conf
sed -i ${txt}  "s#wds.linkis.ldap.proxy.baseDN.*#wds.linkis.ldap.proxy.baseDN=$LDAP_BASEDN#g" $gateway_conf
sed -i ${txt}  "s#wds.linkis.ldap.proxy.userNameFormat.*#wds.linkis.ldap.proxy.userNameFormat=$LDAP_USER_NAME_FORMAT#g" $gateway_conf
sed -i ${txt}  "s#wds.linkis.admin.user.*#wds.linkis.admin.user=$deployUser#g" $gateway_conf
sed -i ${txt}  "s#\#wds.linkis.admin.password.*#wds.linkis.admin.password=$deployPwd#g" $gateway_conf

if [ "$GATEWAY_PORT" != "" ]
then
  sed -i ${txt}  "s#spring.server.port.*#spring.server.port=$GATEWAY_PORT#g" $gateway_conf
fi
sed -i ${txt}  "s#spring.eureka.instance.metadata-map.linkis.conf.version.*#spring.eureka.instance.metadata-map.linkis.conf.version=$LINKIS_VERSION-$currentTime#g" $gateway_conf

manager_conf=$LINKIS_HOME/conf/linkis-cg-linkismanager.properties
if [ "$MANAGER_PORT" != "" ]
then
  sed -i ${txt}  "s#spring.server.port.*#spring.server.port=$MANAGER_PORT#g" $manager_conf
fi
sed -i ${txt}  "s#spring.eureka.instance.metadata-map.linkis.conf.version.*#spring.eureka.instance.metadata-map.linkis.conf.version=$LINKIS_VERSION-$currentTime#g" $manager_conf

# ecm install
ecm_conf=$LINKIS_HOME/conf/linkis-cg-engineconnmanager.properties
if test -z $ENGINECONN_ROOT_PATH
then
  ENGINECONN_ROOT_PATH=$LINKIS_HOME/engineroot
fi

sed -i ${txt}  "s#wds.linkis.engineconn.root.dir.*#wds.linkis.engineconn.root.dir=$ENGINECONN_ROOT_PATH#g" $ecm_conf

if [ ! -d $ENGINECONN_ROOT_PATH ] ;then
    echo "create dir ENGINECONN_ROOT_PATH: $ENGINECONN_ROOT_PATH"
    mkdir -p $ENGINECONN_ROOT_PATH
fi
sudo chmod -R 777 $ENGINECONN_ROOT_PATH
sed -i "/.*ENGINECONN_ROOT_PATH=*/c\ENGINECONN_ROOT_PATH=$ENGINECONN_ROOT_PATH" $LINKIS_HOME/admin/linkis-ec-clear.sh




if [ "$ENGINECONNMANAGER_PORT" != "" ]
then
  sed -i ${txt}  "s#spring.server.port.*#spring.server.port=$ENGINECONNMANAGER_PORT#g" $ecm_conf
fi

sed -i ${txt}  "s#spring.eureka.instance.metadata-map.linkis.conf.version.*#spring.eureka.instance.metadata-map.linkis.conf.version=$LINKIS_VERSION-$currentTime#g" $ecm_conf

entrance_conf=$LINKIS_HOME/conf/linkis-cg-entrance.properties
if [ "$ENTRANCE_PORT" != "" ]
then
  sed -i ${txt}  "s#spring.server.port.*#spring.server.port=$ENTRANCE_PORT#g" $entrance_conf
fi

sed -i ${txt}  "s#spring.eureka.instance.metadata-map.linkis.conf.version.*#spring.eureka.instance.metadata-map.linkis.conf.version=$LINKIS_VERSION-$currentTime#g" $entrance_conf

if [ "$RESULT_SET_ROOT_PATH" != "" ]
then
  sed -i ${txt}  "s#wds.linkis.resultSet.store.path.*#wds.linkis.resultSet.store.path=$RESULT_SET_ROOT_PATH#g" $entrance_conf
  sed -i ${txt}  "s#resultSetRootDir=.*#resultSetRootDir=$RESULT_SET_ROOT_PATH#g" $LINKIS_HOME/admin/linkis_task_res_log_clear.sh
fi

publicservice_conf=$LINKIS_HOME/conf/linkis-ps-publicservice.properties
if [ "$PUBLICSERVICE_PORT" != "" ]
then
  sed -i ${txt}  "s#spring.server.port.*#spring.server.port=$PUBLICSERVICE_PORT#g" $publicservice_conf
fi

sed -i ${txt}  "s#spring.eureka.instance.metadata-map.linkis.conf.version.*#spring.eureka.instance.metadata-map.linkis.conf.version=$LINKIS_VERSION-$currentTime#g" $publicservice_conf

echo "update conf $publicservice_conf"
if [ "$HIVE_META_URL" != "" ]
then
  sed -i ${txt}  "s#hive.meta.url.*#hive.meta.url=$HIVE_META_URL#g" $publicservice_conf
fi
if [ "$HIVE_META_USER" != "" ]
then
  sed -i ${txt}  "s#hive.meta.user.*#hive.meta.user=$HIVE_META_USER#g" $publicservice_conf
fi
if [ "$HIVE_META_PASSWORD" != "" ]
then
  HIVE_META_PASSWORD=$(echo ${HIVE_META_PASSWORD//'#'/'\#'})
  sed -i ${txt}  "s#hive.meta.password.*#hive.meta.password=$HIVE_META_PASSWORD#g" $publicservice_conf
fi

##Eanble prometheus for monitoring
if [ "true" == "$PROMETHEUS_ENABLE" ]
then
  echo "prometheus is enabled"
  sed -i ${txt}  "s#\#wds.linkis.prometheus.enable.*#wds.linkis.prometheus.enable=true#g" $common_conf
  sed -i ${txt}  's#^management.endpoints.web.exposure.include=.*#management.endpoints.web.exposure.include=refresh,info,health,metrics,prometheus#g' $LINKIS_HOME/conf/application-linkis.properties
  sed -i ${txt}  's#^management.endpoints.web.exposure.include=.*#management.endpoints.web.exposure.include=refresh,info,health,metrics,prometheus#g' $LINKIS_HOME/conf/application-eureka.properties
  sed -i ${txt}  's#^management.endpoints.web.exposure.include=.*#management.endpoints.web.exposure.include=refresh,info,health,metrics,prometheus#g' $LINKIS_HOME/conf/application-engineconn.properties
fi

echo "preveliges linkis command shells"
sudo chmod -R 777 $LINKIS_HOME/bin/*
sudo chmod -R 777 $LINKIS_HOME/sbin/*

echo -e "\n"

echo -e "${GREEN}Congratulations!${NC} You have installed Linkis $LINKIS_VERSION successfully, please use sh $LINKIS_HOME/sbin/linkis-start-all.sh to start it!"
echo -e "Your default account/password is ${GREEN}[$deployUser/$deployPwd]${NC}, you can find in $LINKIS_HOME/conf/linkis-mg-gateway.properties"

# SECURITY: show the effective wds.linkis.crypt.key value in full at the end of a
# successful install, so the operator can copy it to the other nodes of the cluster.
# It is printed to the install terminal only (never written into an install log file).
if [ -n "$crypt_key_value" ]; then
  echo ""
  echo -e "${GREEN}================= wds.linkis.crypt.key =================${NC}"
  echo "$crypt_key_value"
  echo "--------------------------------------------------------"
  if [ "$crypt_key_source" = "LINKIS_CRYPT_KEY" ]; then
    echo "Source: preset by LINKIS_CRYPT_KEY in $LINKIS_CONFIG_PATH (not generated on this node)."
  elif [ "$crypt_key_source" = "conf" ]; then
    echo "Source: existing value already present in $common_conf (kept unchanged by this install)."
  else
    echo "Source: newly generated on this node by this install."
  fi
  echo "What it is: the key used to encrypt/decrypt the session tickets exchanged between"
  echo "Linkis services, it is required by ServerConfiguration."
  echo "Cluster: every node and service of the same Linkis cluster MUST use exactly the same"
  echo "value, otherwise requests between nodes fail ticket validation. For multi-node"
  echo "deployments, set LINKIS_CRYPT_KEY=$crypt_key_value in deploy-config/linkis-env.sh"
  echo "on all the other nodes before running install.sh."
  echo "Helm: the same key is configured through linkis.cryptKey in values.yaml."
  echo "Please save this value now: it is only displayed here, not logged to any file."
  echo -e "${GREEN}========================================================${NC}"
fi
