package lab.delivery;

import java.util.Map;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@SpringBootApplication
@RestController
public class SampleService {
    public static void main(String[] args) {
        SpringApplication.run(SampleService.class, args);
    }

    @GetMapping("/")
    public Map<String, String> status() {
        return Map.of("service", "sample-service");
    }
}
