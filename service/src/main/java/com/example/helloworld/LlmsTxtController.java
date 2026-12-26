package com.example.helloworld;

import org.springframework.core.io.ClassPathResource;
import org.springframework.core.io.Resource;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
class LlmsTxtController {

	private static final Resource LLMS_TXT = new ClassPathResource("static/llms.txt");

	// liefert src/main/resources/static/llms.txt mit charset aus; der Static-Resource-Handler
	// setzt nur "text/plain" ohne charset, die Datei enthaelt aber Umlaute
	@GetMapping(value = "/llms.txt", produces = "text/plain;charset=UTF-8")
	Resource llmsTxt() {
		return LLMS_TXT;
	}

}
