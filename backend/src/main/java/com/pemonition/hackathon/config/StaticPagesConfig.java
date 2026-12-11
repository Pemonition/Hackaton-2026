package com.pemonition.hackathon.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.ViewControllerRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** Serves the static pitch and team hub pages from their folder URLs. */
@Configuration
class StaticPagesConfig implements WebMvcConfigurer {

    @Override
    public void addViewControllers(ViewControllerRegistry registry) {
        registry.addViewController("/pitch/").setViewName("forward:/pitch/index.html");
        registry.addViewController("/hub/").setViewName("forward:/hub/index.html");
        registry.addViewController("/hub/apresentacao/").setViewName("forward:/hub/apresentacao/presentation.html");
        registry.addRedirectViewController("/hub", "/hub/");
    }
}
