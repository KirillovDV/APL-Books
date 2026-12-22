-- Non-routable test endpoints. The container has no network.
return {
    provider_settings={
        openai_demo={default=true,display_name="DeepSeek",model="deepseek-flash",
                     base_url="https://offline.invalid/v1",api_key=string.rep("x",36)},
        openai_second={display_name="DeepSeek · 2",model="deepseek-reasoner",
                       base_url="https://offline.invalid/v1",api_key=string.rep("y",36)},
    },
    features={},
}
