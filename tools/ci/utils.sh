export ESP_ZIGBEE_SDK_HTTP="https://gitlab-ci-token:${CI_JOB_TOKEN}@${ESP_GITLAB}/espressif/esp-zigbee-sdk.git"
export ESP_IDF_HTTP="https://gitlab-ci-token:${CI_JOB_TOKEN}@${ESP_GITLAB}/espressif/esp-idf.git"
shopt -s globstar # Allow ** for recursive matches

function setup_idf() {
    idf_ref="${CI_COMMIT_REF_NAME}"
    [ "$idf_ref" == "master" ] && idf_ref="${IDF_VERSION}"
    echo "Try to fetch ${idf_ref}"
    git clone --depth=1 -b ${idf_ref} ${ESP_IDF_HTTP} || git clone --depth=1 -b ${IDF_VERSION} ${ESP_IDF_HTTP}

    pushd esp-idf
    git submodule update --init --depth=1
    ./install.sh
    . ./export.sh
    popd
}

function setup_esp_sdk() {
    git clone --depth=1 -b $CI_COMMIT_REF_NAME ${ESP_ZIGBEE_SDK_HTTP} || git clone --depth=1 -b release/v1.0 ${ESP_ZIGBEE_SDK_HTTP}
}

function update_cmake_dependency() {
    echo ${IDF_PATH}
    cp -r $CI_PROJECT_DIR/esp-zigbee-sdk/components/esp-zigbee-lib ${IDF_PATH}/components/espressif__esp-zigbee-lib
    # copy esp-zboss-lib to esp-idf
    mkdir ${IDF_PATH}/components/espressif__esp-zboss-lib
    cp -r $CI_PROJECT_DIR/include ${IDF_PATH}/components/espressif__esp-zboss-lib
    cp -r $CI_PROJECT_DIR/lib ${IDF_PATH}/components/espressif__esp-zboss-lib
    cp $CI_PROJECT_DIR/idf_component.yml ${IDF_PATH}/components/espressif__esp-zboss-lib
    cp $CI_PROJECT_DIR/CMakeLists.txt ${IDF_PATH}/components/espressif__esp-zboss-lib
    ls -lf ${IDF_PATH}/components/espressif__esp-zboss-lib
    # end copy
    sed -i "/\besp-zboss-lib\b/d;/\besp-zigbee-lib\b/d" ${IDF_PATH}/examples/zigbee/**/main/idf_component.yml
    sed -i "/\besp-zboss-lib\b/d;/\besp-zigbee-lib\b/d" $CI_PROJECT_DIR/esp-zigbee-sdk/examples/**/main/idf_component.yml
    sed -i "/\besp-zboss-lib\b/d;/\besp-zigbee-lib\b/d" $CI_PROJECT_DIR/esp-zigbee-sdk/components/*/idf_component.yml
}

function update_idf_cmake_list() {
    echo "IDF_VERSION: $IDF_VERSION"
    if [ "$IDF_VERSION" == "v5.5.1" ]; then
        sed -i "/idf_component_register(/ s/$/ REQUIRES espressif__esp-zigbee-lib espressif__esp-zboss-lib/" "${IDF_PATH}"/examples/zigbee/**/main/CMakeLists.txt
    fi
}

function build_example() {
    local example_dir="$1"
    shift
    pushd $example_dir || exit 1
    for target in "$@"; do
        echo "build example: ${example_dir} for target: ${target}"
        idf.py -B build_${target}_default set-target ${target}
        idf.py -B build_${target}_default build
    done
    popd
}

function build_rcp_gateway() {
    local gateway_dir="$1"
    local update_rcp="$2"

    update_gateway_wifi_config $gateway_dir
    pushd $CI_PROJECT_DIR/esp-idf/examples/openthread/ot_rcp
    echo "CONFIG_OPENTHREAD_NCP_VENDOR_HOOK=y" >> sdkconfig.defaults
    idf.py set-target esp32h2
    idf.py build
    popd

    pushd $gateway_dir
    if [ "$update_rcp" == "true" ]; then
        sed -i '/^CONFIG_ZIGBEE_GW_AUTO_UPDATE_RCP=.*/d' $gateway_dir/sdkconfig.defaults
        echo 'CONFIG_ZIGBEE_GW_AUTO_UPDATE_RCP=y' >> $gateway_dir/sdkconfig.defaults
    fi
    echo 'CONFIG_ESP_TASK_WDT_CHECK_IDLE_TASK_CPU0=n' >> $gateway_dir/sdkconfig.defaults
    echo 'CONFIG_ESP_TASK_WDT_CHECK_IDLE_TASK_CPU1=n' >> $gateway_dir/sdkconfig.defaults
    build_example $gateway_dir esp32s3
    popd
}

function update_gateway_wifi_config() {
    local gateway_dir="$1"
    pushd "$gateway_dir" || exit 1
    sed -i '/^CONFIG_EXAMPLE_WIFI_SSID=.*/d' sdkconfig.defaults
    sed -i '/^CONFIG_EXAMPLE_WIFI_PASSWORD=.*/d' sdkconfig.defaults
    echo "CONFIG_EXAMPLE_WIFI_SSID=\"zigbee_ci_1\"" >> sdkconfig.defaults
    echo "CONFIG_EXAMPLE_WIFI_PASSWORD=\"espressif\"" >> sdkconfig.defaults
    popd
}
